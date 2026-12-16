# frozen_string_literal: true

if ENV["TEST_DATABASE_URL"] && ENV["BUNDLE_WITH"].to_s.include?("integrations")
  require "json_schemer"
  require "factory_bot"
  require_relative "../factories/records"

  RSpec.describe("PostgreSQL records", :http) do
    let(:db) { @database }
    let(:path) { "/api/v1/records" }
    let(:settings) do
      settings_for("RECORDS_ENABLED" => "true", "OUTBOX_ENABLED" => "true", "DATABASE_URL" => ENV.fetch("TEST_DATABASE_URL"),
        "WEBHOOK_URL" => "https://example.com", "WEBHOOK_SECRET" => SecureRandom.hex,
        "CLIENT_API_KEYS" => JSON.generate(other: ["other" * 8]))
    end
    let(:record) { { external_id: "item", payload: { "a" => 1, "b" => true } } }
    let(:webhook) { double("Webhook") }

    around do |example|
      schema = "test_#{SecureRandom.hex(8)}"
      admin = RackApi::Database.connect(ENV.fetch("TEST_DATABASE_URL"))
      admin.run("CREATE SCHEMA #{schema}")
      begin
        @database = RackApi::Database.connect(ENV.fetch("TEST_DATABASE_URL"), search_path: schema)
        raise "Wrong schema" unless @database.get(Sequel.function(:current_schema)) == schema

        RackApi::Database.migrate(@database)
        example.run
      ensure
        @database&.disconnect
        admin.run("DROP SCHEMA #{schema} CASCADE")
        admin.disconnect
      end
    end

    before do
      allow(RackApi::Database).to(receive(:pool).and_return(db))
      header "Content-Type", "application/json"
      header "Origin", "https://client.example"
      authorize_api
    end

    def check(status)
      expect(last_response.status).to(eq(status), last_response.body + log_output.string.lines.last(4).join)
      expect(last_response["access-control-allow-origin"]).to(eq("https://client.example"))
      if status >= 400
        expect(json_body["request_id"]).to(eq(last_response["x-request-id"]))
        expect(json_body["errors"].first["code"]).not_to(be_empty)
      elsif status != 204
        contract = JSONSchemer.openapi(YAML.safe_load_file("docs/openapi.yaml"))
        route = last_request.path.sub("/item", "/%7Bid%7D").gsub("/", "~1")
        schema = contract.ref("#/paths/#{route}/#{last_request.request_method.downcase}/responses/#{status}/content/application~1json/schema")
        expect(schema.validate(json_body).to_a).to(be_empty)
      end
    end

    it "groups filtered tenant records before pagination" do
      2.times { |i| post path, JSON.generate(external_id: "r#{i}", payload: { category: "a", status: "open" }) }
      get "/api/v2/records?category=a&facet=status&limit=1&sort=desc"
      check(200)
      expect(json_body.dig("meta", "facets")).to(eq([{ "value" => "open", "count" => 2 }]))
      get "#{path}?facet=status"
      check(422)
      get "/api/v2/records?facet=private"
      check(422)
      header "Api-Key", "other" * 8
      get "/api/v2/records?facet=category"
      check(200)
      expect(json_body.dig("meta", "facets")).to(eq([]))
    end

    it "replays tenant snapshots transactionally and redacts purges" do
      allow(settings).to(receive(:record_events).and_return(true))
      repo = RecordRepository.new(db, tenant: "demo", settings: settings)
      history = RecordHistory.new(db, "demo")
      repo.create("one", { "x" => 1 })
      first = db[:record_events].get(:id)
      repo.change("one", 1, "updated") { { payload: { "x" => 2 } } }
      projection = RecordProjection.new(db, "demo")
      expect(projection.summary).to(eq([{ action: "updated", total: 1 }]))
      expect(projection.recent.first).to(include(external_id: "one", version: 2))
      expect(RecordProjection.new(db, "other").recent).to(eq([]))
      expect(history.replay("one", through: first)[:payload]["x"]).to(eq(1))
      expect(history.replay("one")[:payload]["x"]).to(eq(2))
      expect(RecordHistory.new(db, "other").replay("one")).to(be_nil)
      db.transaction(rollback: :always) { repo.create("two", {}) }
      expect(history.replay("two")).to(be_nil)
      repo.change("one", 2, "deleted") { { deleted_at: Time.now } }
      expect(history.replay("one")).to(be_nil)
      expect(projection.recent).to(eq([]))
      repo.recover("one", 3, purge: true)
      expect(history.replay("one", through: first)).to(be_nil)
    end

    it "coordinates maintenance across database sessions and releases after errors" do
      lock = RackApi::JobLock
      expect do
        lock.try(db, "maintenance") do
          expect(Thread.new { lock.try(db, "maintenance") { raise "duplicate" } }.value).to(be(false))
          raise "failed"
        end
      end.to(raise_error("failed"))
      expect(Thread.new { lock.try(db, "maintenance") {} }.value).to(be(true))
    end

    it "shares records across API versions and protects v2" do
      post path, JSON.generate(record)
      check(201)
      get "/api/v2/records/item"
      check(200)
      expect(last_response["X-API-Version"]).to(eq("2"))
      expect(last_response["Sunset"]).to(be_nil)
      get "/api/v2/records?limit=0"
      check(422)
      header "Api-Key", nil
      get "/api/v2/records"
      check(401)
    end

    it "satisfies the inventory client contract against the real provider" do
      contract = JSON.parse(File.read("spec/consumers/inventory.json"))
      post contract.fetch("path"), JSON.generate(contract.fetch("request"))
      check(201)
      get contract.fetch("path")
      check(200)
      item = json_body.fetch("data").first
      expect(contract.fetch("required") - item.keys).to(be_empty)
      expect(item).to(include(contract.fetch("request")))
    end

    it "upgrades an existing previous-release tenant without changing record versions" do
      RackApi::Database.migrate(db, target: 8)
      db[:records].insert(tenant_id: "old", external_id: "retained", payload: Sequel.pg_jsonb({ x: 2 }), lock_version: 7)
      RackApi::Database.migrate(db)
      row = RecordRepository.new(db, tenant: "old").find("retained")
      expect(row[:lock_version]).to(eq(7))
      expect(row[:payload]["x"]).to(eq(2))
      expect(db.table_exists?(:subscriptions)).to(be(true))
    end

    it "accepts signed billing events once and resists stale plan changes" do
      key = SecureRandom.hex(32)
      config = settings_for("BILLING_ENABLED" => "true", "DATABASE_URL" => ENV.fetch("TEST_DATABASE_URL"),
        "STRIPE_CUSTOMERS" => '{"shop":"cus_demo"}', "STRIPE_PRICES" => '{"pro":"price_demo"}', "STRIPE_WEBHOOK_SECRET" => key)
      endpoint = Rack::MockRequest.new(RackApi::Billing.new(config, client: double))
      expect(endpoint.post("/", input: "{}").status).to(eq(400))
      [2, 2, 1].each do |n|
        data = { customer: "cus_demo", status: n == 1 ? "canceled" : "active", items: { data: [{ price: { id: "price_demo" } }] } }
        body = JSON.generate(object: "event", id: "evt_#{n}", type: "customer.subscription.updated", created: n, data: { object: data })
        now = Time.now.to_i
        signature = OpenSSL::HMAC.hexdigest("sha256", key, "#{now}.#{body}")
        expect(endpoint.post("/", input: body, "HTTP_STRIPE_SIGNATURE" => "t=#{now},v1=#{signature}").status).to(eq(204))
      end
      expect(config.plan("shop").tier).to(eq("pro"))
      expect(db[:billing_events].count).to(eq(2))
    end

    it "deduplicates transactional consumers and replays failed events" do
      bus = RackApi::EventBus.new(db, group: "billing", schemas: { ["order", 1] => ->(data) { data.key?("sku") } })
      event = { "tenant" => "shop", "type" => "order", "version" => 1, "data" => { "sku" => "x" }, "id" => "unique" }
      expect { bus.deliver(event.merge("version" => 2)) }.to(raise_error(ArgumentError))
      bus.deliver(event) { raise "rollback" }
      expect(db[:event_inbox].count).to(eq(0))
      expect(bus).to(receive(:redis).with("XADD", anything, "*", "event", anything))
      expect(bus.replay("unique")).to(eq("unique"))
      calls = 0
      2.times { bus.deliver(event) { calls += 1 } }
      expect(calls).to(eq(1))
      expect(db[:event_failures].count).to(eq(0))
      allow(bus).to(receive(:redis).and_return("OK", ["0", []], { "#{RackApi.settings.app_name}.events" => [["1", ["event", JSON.generate(event)]]] }, 1))
      bus.poll { raise "duplicate" }
      expect(db[:event_inbox].count).to(eq(1))
    end

    it "previews cron, adds edges and cancels selected jobs atomically" do
      allow(settings).to(receive(:admin_write).and_return(true))
      admin = Management::Execute.new(db, settings)
      expect(admin.call(action: "preview", cron: "0 * * * *").size).to(eq(5))
      first = BatchRepository.new(db, tenant: "demo").enqueue(["one"])[:id]
      child = admin.call(tenant: "demo", action: "chain", id: "two", ids: first, condition: "completed")
      admin.call(tenant: "demo", action: "cancel_many", ids: [first, child[:id]].join(","))
      expect(db[:batch_jobs].where(state: "cancelled").count).to(eq(2))
    end

    it "claims each workflow revision once across parallel ticks" do
      require_relative "../../modules/jobs/boot"
      Sequel::Migrator.run(db, "modules/jobs/migrations", table: :module_jobs_schema)
      allow(RackApi).to(receive(:settings).and_return(settings))
      allow(settings).to(receive(:jobs_enabled).and_return(true))
      allow(RackApi::Database).to(receive(:pool).and_return(db))
      id = RackApi::WorkflowRun.new(db, "demo").start("version: 1\nnodes: {ship: {items: [one]}}")
      queue = double(size: 0)
      require "sidekiq/api"
      allow(Sidekiq::Queue).to(receive(:new).with("low").and_return(queue))
      expect(WorkflowTickJob).to(receive(:perform_async).with("demo", id, anything))
      ProcessBatchJob.new.perform
      revision = db[:workflow_runs].get(:updated_at).iso8601(6)
      threads = Array.new(2) { Thread.new { WorkflowTickJob.new.perform("demo", id, revision) } }
      threads.each(&:value)
      expect(db[:batch_jobs].count).to(eq(1))
      finished = db[:workflow_runs].get(:updated_at)
      WorkflowTickJob.new.perform("demo", id, revision)
      expect(db[:workflow_runs].get(:updated_at)).to(eq(finished))
    end

    it "persists workflow signals and prevents duplicate dispatch after restart" do
      require_relative "../../modules/jobs/boot"
      Sequel::Migrator.run(db, "modules/jobs/migrations", table: :module_jobs_schema)
      run = RackApi::WorkflowRun.new(db, "demo")
      id = run.start("version: 1\nnodes: {ship: {items: [one], event: paid, approval: true}}")
      run.advance(id, "pause")
      run.advance(id, "event", "paid")
      run.advance(id, "approve", "ship")
      expect(db[:batch_jobs].count).to(eq(0))
      mapping = run.advance(id, "resume")
      expect(RackApi::WorkflowRun.new(db, "demo").advance(id)).to(eq(mapping))
      expect(db[:batch_jobs].count).to(eq(1))
      expect { RackApi::WorkflowRun.new(db, "other").advance(id) }.to(raise_error(KeyError))
    end

    it "round-trips transfer jobs through bounded S3 reads and handles provider outages" do
      require "aws-sdk-s3"
      key = "demo/#{SecureRandom.uuid}.json"
      storage = Aws::S3::Client.new(stub_responses: true)
      allow(Aws::S3::Client).to(receive(:new).and_return(storage))
      allow(ENV).to(receive(:fetch).and_call_original)
      allow(ENV).to(receive(:fetch).with("S3_BUCKET").and_return("demo-bucket"))
      transfer = TransferRecordsJob.new
      allow(transfer).to(receive(:once).and_yield)
      storage.stub_responses(:get_object, body: JSON.generate([record]))
      transfer.perform("demo", "import", key)
      transfer.perform("demo", "export", key)
      request = storage.api_requests.last.fetch(:params)
      expect(JSON.parse(request.fetch(:body)).first.fetch("external_id")).to(eq("item"))
      storage.stub_responses(:get_object, body: "invalid")
      expect { transfer.perform("demo", "import", key) }.to(raise_error(ArgumentError))
      storage.stub_responses(:get_object, "ServiceUnavailable")
      expect { transfer.perform("demo", "import", key) }.to(raise_error(Aws::S3::Errors::ServiceError))
      expect(db[:records].count).to(eq(1))
    end

    it "retains tenant boundaries during cache and relationship lookups" do
      allow(settings).to(receive(:cache_ttl).and_return(60))
      allow(RackApi::Cache).to(receive(:redis).and_return(nil, "OK", 1))
      klass = Class.new(RecordRepository)
      klass.const_set(:RELATIONS, { "parent" => :records })
      repo = klass.new(db, tenant: "demo", settings: settings)
      repo.create("a", { "parent" => "a" })
      row = repo.find("a")
      expect(row[:external_id]).to(eq("a"))
      expect(repo.related([row], "parent").keys).to(eq(["a"]))
      expect(repo.find("unknown")).to(be_nil)
      expect { repo.related([row], "secret") }.to(raise_error(RackApi::Errors::ValidationError))
    end

    it "collects database, replica, queue and worker health without exposing worker IDs" do
      config = settings_for("MONITORING_ENABLED" => "true", "METRICS_TOKEN" => SecureRandom.hex, "RECORDS_ENABLED" => "true",
        "DATABASE_URL" => ENV.fetch("TEST_DATABASE_URL"))
      metrics = RackApi::Metrics.new(config)
      redis = double("Redis", call: { "client_demo" => 1, "route:count" => 3 })
      allow(Sidekiq).to(receive(:redis).and_yield(redis))
      allow(Sidekiq::ProcessSet).to(receive(:new).and_return([{ "identity" => "internal-host", "rss" => 3 }]))
      allow(Sidekiq::Stats).to(receive(:new).and_return(double(failed: 0, dead_size: 0)))
      allow(Sidekiq::Queue).to(receive(:new).and_return(double(size: 0, latency: 0)))
      allow(RackApi.settings).to(receive(:replica).and_return("replica"))
      allow(RackApi::Database).to(receive(:replica).and_return(db))
      metrics.client("demo")
      text = metrics.send(:collect).join("\n")
      expect(text).to(include("rack_db_connections", "rack_replica_replay_bytes 0", "rack_worker_memory_bytes", "rack_client_requests_total"))
      expect(text).not_to(include("internal-host"))
      allow(RackApi::Database).to(receive(:replica).and_raise(Sequel::DatabaseError))
      expect(metrics.send(:collect)).to(include("rack_replica_replay_bytes -1"))
    end

    it "prunes old partitions but preserves similarly named unrelated tables" do
      db.run("CREATE TABLE audit_entries_archive_20000101 PARTITION OF audit_entries_archive FOR VALUES FROM ('2000-01-01') TO ('2000-02-01')")
      db.run("CREATE TABLE audit_entries_archive_20000201(id int)")
      RackApi::Archive.prune(db, 3)
      expect(db.tables).not_to(include(:audit_entries_archive_20000101))
      expect(db.tables).to(include(:audit_entries_archive_20000201))
    end

    it "revokes active managed grants only for the suspended tenant" do
      allow(settings).to(receive_messages(admin_write: true, managed_keys: true))
      store = RackApi::KeyStore.new(db, settings)
      store.issue("demo", "reader")
      key = store.issue("other", "reader")
      result = Management::Execute.new(db, settings).call(action: "suspend", tenant: "demo")
      expect(result).to(eq(revoked: 1))
      expect(store.lookup(id: key[:id])).not_to(be_nil)
    end

    it "samples table growth, locks and bounded query plans" do
      stats = RackApi::Diagnostics.new(db)
      2.times { stats.snapshot }
      expect(stats.tables.map { |row| row[:relname] }).to(include("records"))
      expect(stats.locks.first).to(have_key(:deadlocks))
      expect(stats.explain).not_to(be_empty)
    end

    it "routes only opted-in developer deliveries within the configured tenant" do
      require "sequel/extensions/migration"
      Sequel::Migrator.run(db, "modules/portal/migrations", table: :module_portal_schema)
      owner = Digest::SHA256.hexdigest("account")
      target = { tenant: "one", owner: owner, events: ["record.created"], url: "https://example.test", secret: SecureRandom.hex }
      subscriptions = RackApi::Subscriptions.new("WEBHOOK_SUBSCRIPTIONS" => JSON.generate(account: target))
      publish = -> { RackApi::Events.publish(db, "one", "record.created", {}, subscriptions: subscriptions) }
      accounts = db[:developer_accounts]
      accounts.insert(owner: owner, tenant_id: "two", subscription: "records")
      publish.call
      expect(db[:outbox_events].count).to(eq(0))
      accounts.update(tenant_id: "one")
      publish.call
      expect(db[:outbox_events].select_map(:destination)).to(eq(["account"]))
      accounts.update(subscription: nil)
      publish.call
      expect(db[:outbox_events].count).to(eq(1))
    end

    it "preserves explicit managed scopes through rotation" do
      store = RackApi::KeyStore.new(db, settings)
      key = store.issue("shop", "admin", scopes: "records:read")
      fresh = store.change(key[:id], rotate: true)
      grant = store.lookup(secret: fresh[:secret])
      expect(grant.allowed?("records:read")).to(be(true))
      expect(grant.allowed?("records:delete")).to(be(false))
    end

    it "encrypts selected fields in every write path and rotates the active key without restart" do
      require "tempfile"
      Tempfile.create do |file|
        keys = %w[first second].to_h { |id| [id, Base64.strict_encode64(SecureRandom.random_bytes(32))] }
        File.write(file.path, JSON.generate(active: "first", keys: keys))
        config = settings_for("FIELD_KEYRING_FILE" => file.path, "ENCRYPTED_FIELDS" => "contact")
        repo = RecordRepository.new(db, tenant: "shop", settings: config)
        item = { "contact" => "sensitive" }
        expect(repo.create("buyer", item)[:payload]).to(eq(item))
        expect(db[:records].get(:payload).to_s).not_to(include("sensitive"))
        File.write(file.path, JSON.generate(active: "second", keys: keys))
        Records::Update.new(repo).call({ "payload" => { "other" => 2 } }, id: "buyer", version: 1, partial: true)
        expect(db[:records].get(:payload)["contact"]["kid"]).to(eq("second"))
        expect(repo.find("buyer")[:payload]).to(include(item))
        repo.bulk([{ "external_id" => "next", "payload" => item }], update: false)
        expect(repo.list(limit: 2).last[:payload]).to(eq(item))
        expect { config.field_cipher.decode(db[:records].first, "other") }.to(raise_error(RackApi::Errors::RequestError))
      end
    end

    it "joins dependencies, pauses and enforces live limits and cron" do
      jobs = BatchRepository.new(db, tenant: "shop")
      parents = %w[left right].map { |item| jobs.enqueue([item])[:id] }
      child = jobs.enqueue(["join"], parents: parents)[:id]
      jobs.transition(child, :pause)
      parents.each { |id| jobs.step(id) }
      expect(jobs.step(child)).to(be(false))
      jobs.transition(child, :resume)
      jobs.step(child)
      expect(jobs.show(child, schedule: true)).to(include(state: "completed", eta_seconds: 0))
      allow(settings).to(receive(:admin_write).and_return(true))
      admin = Management::Execute.new(db, settings)
      admin.call(action: "schedule", tenant: "shop", id: "scheduled", cron: "*/5 * * * *")
      db[:batch_schedules].update(due: Time.now - 10)
      allow(RackApi).to(receive(:settings).and_return(settings))
      allow(settings).to(receive(:jobs_enabled).and_return(true))
      ProcessBatchJob.new.perform
      expect(db[:batch_jobs].count).to(eq(4))
      admin.call(action: "limits", tenant: "shop", slots: "2", per_minute: "1")
      expect { jobs.enqueue(["extra"]) }.to(raise_error(RackApi::Errors::RequestError, "Batch limit reached"))
    end

    it "defers dependent and scheduled jobs and streams completed progress" do
      allow(settings).to(receive(:jobs_enabled).and_return(true))
      allow(RackApi).to(receive(:settings).and_return(settings))
      url = "/api/v1/jobs"
      post url, JSON.generate(external_ids: ["a"], run_at: "bad")
      check(422)
      post url, JSON.generate(external_ids: ["a"], priority: 2, run_at: (Time.now + 150).utc.iso8601)
      check(202)
      id = json_body.dig("data", "id")
      post url, JSON.generate(external_ids: ["b"], depends_on: id)
      check(202)
      child = json_body.dig("data", "id")
      batch = BatchRepository.new(db, tenant: "default")
      expect(batch.step(id)).to(be(false))
      expect(batch.step(child)).to(be(false))
      db[:batch_jobs].where(id: id).update(run_at: Time.now - 10)
      2.times { ProcessBatchJob.new.perform }
      get "#{url}/#{child}/events"
      expect(last_response.body).to(include("event: progress", "completed", "depends_on", id))
      header "Api-Key", "other" * 8
      get "#{url}/#{child}/events"
      check(404)
    end

    it "rolls back storage excess and reports tenant counters" do
      plan = RackApi::Plan.new("shop", { "tier" => "free", "storage" => 1 })
      allow(settings).to(receive(:plans).and_return("shop" => plan))
      repo = RecordRepository.new(db, tenant: "shop", settings: settings)
      expect { repo.create("id", { value: 1 }) }.to(raise_error(RackApi::Errors::RequestError, /quota/))
      expect(repo.find("id")).to(be_nil)
      allow(RackApi::Middleware::Traffic).to(receive(:redis).and_return(30, 50, -1, [1, 2, 3]))
      plan.charge("test")
      plan.charge("test", bytes: 5)
      expect { plan.charge("test") }.to(raise_error(RackApi::Errors::RequestError, /quota/))
      expect(plan.usage("test")).to(include(today: 1, month: 2, uploaded: 3))
    end

    it "expires audit rows and key grants without removing recent events" do
      allow(settings).to(receive(:audit_days).and_return(3))
      allow(RackApi).to(receive(:settings).and_return(settings))
      key = RackApi::KeyStore.new(db, settings).issue("shop", "reader")
      db[:managed_keys].where(id: key[:id]).update(expires_at: Time.now - 10)
      [Time.now, Time.now - 900_000].each do |time|
        db[:audit_entries].insert(tenant_id: "shop", key_id: key[:id], operation: "read", request_id: "test", status: 200, created_at: time)
      end
      MaintainOperationsJob.new.perform
      expect(db[:managed_keys].get(:revoked_at)).not_to(be_nil)
      expect(db[:audit_entries].count).to(eq(1))
    end

    it "requires administrative credentials and a CSRF token for key rotation, revocation and management" do
      config = settings_for("DATABASE_URL" => ENV.fetch("TEST_DATABASE_URL"), "ADMIN_ENABLED" => "true",
        "ADMIN_USERNAME" => "operator", "ADMIN_PASSWORD" => SecureRandom.hex, "ADMIN_SESSION_SECRET" => SecureRandom.hex(64),
        "MANAGED_KEYS" => "true", "ADMIN_WRITE" => "true", "OAUTH_CLIENT_CREDENTIALS" => "true")
      client = Rack::Test::Session.new(Rack::MockSession.new(RackApi::Application.build(settings: config, logger: logger)))
      client.get("/admin")
      expect(client.last_response.status).to(eq(401))
      client.basic_authorize(config.admin_user, config.admin_password)
      %w[app.webmanifest console-icon.svg console-worker.js].each do |asset|
        client.get("/admin/#{asset}")
        expect(client.last_response.status).to(eq(200))
      end
      allow(RackApi::Cache).to(receive(:redis).and_return(nil))
      client.get("/admin/preferences")
      expect(client.last_response.status).to(eq(200))
      client.post("/admin/preferences?language=sr")
      expect(client.last_response.status).to(eq(403))
      RackApi::Admin::PAGES.each do |page|
        client.get("/admin/#{page}")
        expect(client.last_response.status).to(eq(200), log_output.string.lines.last(3).join)
      end
      client.header("Accept", "text/event-stream")
      client.get("/admin/overview")
      expect(client.last_response.body).to(include("retry: 5000"))
      db[:audit_entries].insert(tenant_id: "demo", key_id: "id", request_id: "=formula", operation: "read", status: 200)
      client.get("/admin/audit?format=csv&status=200")
      expect(client.last_response.body).to(include("'=formula"))
      client.header("Accept", "application/json")
      client.get("/api/v1/examples?token=redactme")
      client.get("/admin/system?stream=requests")
      expect(client.last_response.body).to(include("duration_ms"))
      expect(client.last_response.body).not_to(include("redactme"))
      client.get("/admin/tables?table=records")
      expect(client.last_response.body).to(include("external_id", "indexes"))
      client.get("/admin/tables?table=managed_keys")
      expect(client.last_response.status).to(eq(422))
      client.get("/admin/search?q=ADMIN_PASSWORD")
      expect(client.last_response.body).to(include("ADMIN_PASSWORD"))
      expect(client.last_response.body).not_to(include(config.admin_password))
      client.get("/admin/search?q=billing")
      expect(client.last_response.body).to(include("module"))
      client.get("/admin/keys")
      csrf = JSON.parse(client.last_response.body).fetch("csrf")
      client.post("/admin/preferences?language=sr", "", "HTTP_X_CSRF_TOKEN" => csrf)
      expect(client.last_response.status).to(eq(200))
      client.post("/admin/preferences?language=unexpected", "", "HTTP_X_CSRF_TOKEN" => csrf)
      expect(client.last_response.status).to(eq(422))
      client.get("/admin/audit?tenant=demo&group=status&days=7")
      expect(client.last_response.body).to(include("count"))
      client.get("/admin/audit?tenant=demo&group=key_id&days=7")
      expect(client.last_response.status).to(eq(422))
      report = { action: "report", tenant: "demo", group: "operation", days: "7", delay: "2" }
      client.post("/admin/audit", report)
      expect(client.last_response.status).to(eq(403))
      expect(AuditReportJob).to(receive(:perform_in).with(120, anything, "demo", "operation", "7"))
      client.post("/admin/audit", report.merge(csrf: csrf))
      expect(client.last_response.status).to(eq(202))
      expect(RackApi::Cache).to(receive(:redis).with("SET", "report", anything, "EX", 86_400).and_return("OK"))
      AuditReportJob.new.perform("report", "demo", "status", "7")
      client.get("/admin/audit?report=latest")
      expect(client.last_response.status).to(eq(200))
      issue = { action: "issue", role: "reader", tenant: "demo" }
      client.post("/admin/keys", issue)
      expect(client.last_response.status).to(eq(403))
      client.post("/admin/keys", issue.merge(csrf: csrf))
      key = JSON.parse(client.last_response.body).fetch("data")
      expect(db[:managed_keys].first.to_s).not_to(include(key["secret"]))
      client.post("/admin/flags", { csrf: csrf, action: "flag", id: "beta", enabled: "true" })
      expect(db[:feature_flags].get(:enabled)).to(be(true))
      client.get("/admin/clients")
      expect(client.last_response.body).to(include("demo"))
      service = Rack::Test::Session.new(Rack::MockSession.new(RackApi::Application.build(settings: config, logger: logger)))
      service.header("Api-Key", key["secret"])
      service.get("/api/v1/examples")
      expect(service.last_response.status).to(eq(200))
      store = {}
      allow(RackApi::Middleware::Traffic).to(receive(:redis)) do |command, name, value, *|
        case command
        when "SET" then store[name] = value
        when "GET" then store[name]
        else 1
        end
      end
      service.header("Api-Key", nil)
      service.basic_authorize(key["id"], key["secret"])
      service.post("/oauth/token", { grant_type: "client_credentials" })
      token = JSON.parse(service.last_response.body).fetch("access_token")
      service.header("Authorization", "Bearer #{token}")
      service.get("/api/v1/examples")
      expect(service.last_response.status).to(eq(200))
      client.header("Content-Type", "application/json")
      client.header("X-CSRF-Token", csrf)
      client.post("/admin/keys", JSON.generate(action: "rotate", id: key.fetch("id")))
      replacement = JSON.parse(client.last_response.body).fetch("data")
      service.get("/api/v1/examples")
      expect(service.last_response.status).to(eq(401))
      client.post("/admin/keys", JSON.generate(action: "revoke", id: replacement.fetch("id")))
      expect(db[:managed_keys].where(revoked_at: nil).count).to(eq(0))
      expect(log_output.string).not_to(include(key["secret"]))
    end

    it "stores successful writes and ETags in PostgreSQL with method separation" do
      allow(settings).to(receive(:durable).and_return(true))
      allow(settings).to(receive(:idempotency_ttl).and_return(60))
      allow(settings).to(receive(:rls).and_return(true))
      header "Idempotency-Key", "stable"
      2.times { post path, JSON.generate(record) }
      check(201)
      expect(last_response["Idempotency-Replayed"]).to(eq("true"))
      header "If-None-Match", '"1"'
      get "#{path}/item"
      expect(last_response.status).to(eq(304))
      header "If-None-Match", nil
      header "If-Match", '"1"'
      2.times { patch "#{path}/item", JSON.generate(payload: { a: 2 }) }
      check(200)
      expect(last_response["Idempotency-Replayed"]).to(eq("true"))
      header "If-Match", '"2"'
      2.times { delete "#{path}/item" }
      check(204)
      expect(last_response["Idempotency-Replayed"]).to(eq("true"))
      expect(db[:request_receipts].count).to(eq(3))
    end

    it "queues one unique batch, resumes between chunks and isolates history" do
      allow(settings).to(receive(:jobs_enabled).and_return(true))
      allow(settings).to(receive(:audit_enabled).and_return(true))
      allow(RackApi).to(receive(:settings).and_return(settings))
      url = "/api/v1/jobs"
      header "Api-Key", nil
      post url, "{}"
      check(401)
      authorize_api
      post url, JSON.generate(external_ids: [])
      check(422)
      post path, JSON.generate(record)
      ids = ["item"] + 129.times.map { |n| "n#{n}" }
      post url, JSON.generate(external_ids: ids)
      check(202)
      id = json_body.dig("data", "id")
      post url, JSON.generate(external_ids: ids.reverse)
      expect(json_body.dig("data", "id")).to(eq(id))
      batch = BatchRepository.new(db, tenant: "default")
      expect(batch.step(id)).to(be(true))
      get "#{url}/#{id}"
      expect(json_body["data"]["processed"]).to(eq(100))
      header "Api-Key", "other" * 8
      get "#{url}/#{id}"
      check(404)
      post "#{url}/#{id}/cancel", "{}"
      check(404)
      authorize_api
      ProcessBatchJob.new.perform
      get "#{url}/#{id}"
      expect(json_body["data"]).to(include("progress" => 100, "matched" => 1, "state" => "completed"))
      expect(json_body["data"]["history"].map { |event| event["state"] }).to(eq(["queued", "running", "completed"]))
      expect(db[:audit_entries].where(tenant_id: "other").count).to(eq(2))
      expect(db[:audit_entries].first[:key_id]).not_to(eq(settings.api_key))
      post "#{url}/#{id}/retry", "{}"
      check(409)
      post url, JSON.generate(external_ids: ids)
      id = json_body.dig("data", "id")
      post "#{url}/#{id}/cancel", "{}"
      expect(json_body["data"]["state"]).to(eq("cancelled"))
      expect(batch.step(id)).to(be(false))
    end

    it "records failed work and lets the owner retry after recovery" do
      allow(settings).to(receive(:jobs_enabled).and_return(true))
      jobs = BatchRepository.new(db, tenant: "default")
      id = jobs.enqueue(["missing"])[:id]
      db.rename_table(:records, :offline)
      expect(jobs.step(id)).to(be(false))
      expect(jobs.show(id)[:state]).to(eq("failed"))
      db.rename_table(:offline, :records)
      post "/api/v1/jobs/#{id}/retry", "{}"
      expect(json_body["data"]["state"]).to(eq("queued"))
      jobs.step(id)
      expect(jobs.show(id)[:state]).to(eq("completed"))
    end

    it "restores or purges only deleted rows at the supplied version" do
      post path, JSON.generate(record)
      header "If-Match", '"1"'
      delete "#{path}/item/purge"
      check(404)
      delete "#{path}/item"
      expect(last_response["etag"]).to(eq('"2"'))
      post "#{path}/item/restore", "{}"
      check(412)
      header "If-Match", '"2"'
      post "#{path}/item/restore", "{}"
      check(200)
      header "If-Match", '"3"'
      delete "#{path}/item"
      header "If-Match", '"4"'
      delete "#{path}/item/purge"
      check(204)
      expect(db[:records].count).to(eq(0))
    end

    it "fans out only subscribed events and respects retry hints" do
      target = { url: "https://example.test", tenant: "default", events: ["record.created"], secret: SecureRandom.hex }
      subscriptions = RackApi::Subscriptions.new("WEBHOOK_SUBSCRIPTIONS" =>
        JSON.generate(a: target, b: target.merge(version: 2), c: target.merge(tenant: "other"), d: target.merge(events: [])))
      allow(settings).to(receive(:subscriptions).and_return(subscriptions))
      post path, JSON.generate(record)
      expect(db[:outbox_events].order(:destination).select_map(:destination)).to(eq(["a", "b"]))
      expect(db[:outbox_events].first(destination: "a")[:payload]["schema_version"]).to(eq(1))
      expect(db[:outbox_events].first(destination: "b")[:payload].to_h).to(include("schema_version" => 2, "event_id" => be_a(String)))
      allow(webhook).to(receive(:deliver).and_raise(RackApi::Integrations::Webhook::RetryLater.new("900")))
      Outbox.new(db).dispatch(webhook)
      expect(db[:outbox_events].max(:available_at)).to(be > Time.now + 890)
    end

    it "keeps bulk query counts bounded and preserves order and tenant data" do
      inputs = FactoryBot.build_list(:record_input, 100).map(&:stringify_keys)
      repo = RecordRepository.new(db, tenant: "a")
      another = RecordRepository.new(db, tenant: "b")
      another.create(inputs.first["external_id"], {})
      Thread.current[:rack_sql] = 0
      10.times do |n|
        rows = inputs.map { |item| item.merge("external_id" => "#{n}_#{item["external_id"]}") }
        repo.bulk(rows, update: false)
      end
      expect(Thread.current[:rack_sql]).to(be < 60)
      repo.bulk(inputs, update: false)
      items = inputs.reverse.map { |input| input.merge("lock_version" => 1, "payload" => { "id" => input["external_id"] }) }
      Thread.current[:rack_sql] = 0
      rows = repo.bulk(items, update: true)
      expect(Thread.current[:rack_sql]).to(be < 10)
      expect(rows.map { |row| row[:payload]["id"] }).to(eq(items.pluck("external_id")))
      expect(another.find(inputs.first["external_id"])[:lock_version]).to(eq(1))
      expect { repo.bulk(items, update: true) }.to(raise_error(RackApi::Errors::RequestError))
      expect { repo.bulk(inputs, update: false) }.to(raise_error(RackApi::Errors::RequestError))
    ensure
      Thread.current[:rack_sql] = nil
    end

    it "rolls back application and outbox rows after a connection is lost" do
      repo = RecordRepository.new(db, tenant: "a", publish: true)
      admin = RackApi::Database.connect(ENV.fetch("TEST_DATABASE_URL"))
      expect do
        db.transaction do
          repo.create("interrupted", {})
          pid = db.get(Sequel.function(:pg_backend_pid))
          admin.get(Sequel.function(:pg_terminate_backend, pid))
          db.get(1)
        end
      end.to(raise_error(Sequel::DatabaseError))
      expect(repo.find("interrupted")).to(be_nil)
      expect(db[:outbox_events].count).to(eq(0))
    ensure
      admin&.disconnect
    end

    it "rolls the migrations back and upgrades existing JSON" do
      RackApi::Database.migrate(db, target: 0)
      expect(db.table_exists?(:records)).to(be(false))
      RackApi::Database.migrate(db, target: 1)
      db[:records].insert(tenant_id: "a", external_id: "x", payload: '{"old":true}')
      RackApi::Integrations::Records.migrate(db)
      repo = RackApi::Integrations::Records.new(db, tenant: "a")
      expect(repo.fetch("x")).to(eq("old" => true))
      repo.put("x", { new: true })
      expect(repo.fetch("x")).to(eq("new" => true))
      expect(RackApi::Integrations::Records.new(db, tenant: "b").fetch("x")).to(be_nil)
    end

    it "round trips bounded CSV and JSON through the transfer worker" do
      require "csv"
      repo = RecordRepository.new(db, tenant: "demo")
      worker = TransferRecordsJob.new
      worker.import(repo, JSON.generate([record]), false)
      body = worker.export(repo, true)
      target = RecordRepository.new(db, tenant: "copy")
      worker.import(target, body, true)
      expect(JSON.parse(worker.export(target, false))).to(eq([record.stringify_keys]))
    end

    it "selects fields, searches documents and applies conditional bulk deletes" do
      post "#{path}/bulk/upsert", JSON.generate(items: [record])
      check(200)
      get "#{path}?gt=0&lt=999&search=item&in=item,other&fields=external_id"
      check(200)
      expect(json_body.fetch("data")).to(eq([{ "external_id" => "item" }]))
      post "#{path}/bulk/delete", JSON.generate(items: [{ external_id: "item", lock_version: 1 }])
      check(200)
      header "Accept", "application/problem+json"
      header "Accept-Language", "sr"
      get "#{path}/item"
      expect(json_body).to(include("status" => 404, "title" => "Nije pronađeno"))
    end

    it "checks credentials, validation, versions, replacement and soft deletes" do
      header "Api-Key", nil
      post path, "{}"
      check(401)
      authorize_api
      post path, "{}"
      check(422)
      post path, JSON.generate(record)
      check(201)
      expect(last_response["etag"]).to(eq('"1"'))
      post path, JSON.generate(record)
      check(409)
      get "#{path}/item"
      check(200)
      expect(json_body["data"]["payload"]).to(eq(record[:payload]))
      expect(json_body["data"]).not_to(have_key("tenant_id"))
      put "#{path}/item", JSON.generate(payload: {})
      check(428)
      header "If-Match", '"1"'
      patch "#{path}/item", JSON.generate(payload: { a: 2 })
      check(200)
      expect(json_body["data"]["payload"]).to(eq("a" => 2, "b" => true))
      delete "#{path}/item"
      check(412)
      header "If-Match", '"2"'
      put "#{path}/item", JSON.generate(payload: { c: 3 })
      check(200)
      expect(json_body["data"]["payload"]).to(eq("c" => 3))
      header "If-Match", '"3"'
      delete "#{path}/item"
      check(204)
      get "#{path}/item"
      check(404)
      expect(db[:outbox_events].count).to(eq(4))
      expect(db[:records].first[:deleted_at]).to(be_a(Time))
    end

    it "isolates tenants and paginates literal search matches" do
      post "#{path}/bulk/create", JSON.generate(items: [record, record.merge(external_id: "second")])
      check(200)
      get path, sort: "desc", limit: 1
      check(200)
      expect(json_body["data"].first["external_id"]).to(eq("second"))
      get path, sort: "desc", cursor: json_body["meta"]["next_cursor"]
      expect(json_body["data"].first["external_id"]).to(eq("item"))
      get path, q: "ITEM", external_id: "item"
      expect(json_body["data"].size).to(eq(1))
      get path, q: "%"
      expect(json_body["data"]).to(be_empty)
      get path, limit: 101
      check(422)
      header "Api-Key", "other" * 8
      get "#{path}/item"
      check(404)
      post path, JSON.generate(record)
      check(201)
    end

    it "rolls back all rows and events on bulk errors" do
      post "#{path}/bulk/create", JSON.generate(items: [record, {}])
      check(422)
      expect(db[:records].count).to(eq(0))
      expect(db[:outbox_events].count).to(eq(0))
      post path, JSON.generate(record)
      post "#{path}/bulk/update", JSON.generate(items: [record.merge(lock_version: 1)])
      check(200)
      post "#{path}/bulk/update", JSON.generate(items: [record.merge(lock_version: 2), record.merge(lock_version: 1)])
      check(412)
      expect(db[:records].get(:lock_version)).to(eq(2))
    end

    it "accepts only one competing write per version" do
      post path, JSON.generate(record)
      client = Rack::MockRequest.new(app)
      requests = 4.times.map do
        Thread.new do
          client.patch("#{path}/item", "HTTP_API_KEY" => settings.api_key, "HTTP_IF_MATCH" => '"1"',
            "CONTENT_TYPE" => "application/json", input: JSON.generate(payload: { x: 2 })).status
        end
      end
      expect(requests.map(&:value).sort).to(eq([200, 412, 412, 412]))
    end

    it "recovers from a webhook timeout and 503 with the original event identity" do
      require "faraday"
      post path, JSON.generate(record)
      id = db[:outbox_events].get(:id)
      connection = double("Provider")
      allow(Faraday).to(receive(:new).and_return(connection))
      adapter = RackApi::Integrations::Webhook.new(url: "https://outage.example.invalid", secret: SecureRandom.hex(32))
      attempts = []
      allow(connection).to(receive(:post)) do |_, _, headers|
        attempts << headers.fetch("Idempotency-Key")
        raise Faraday::TimeoutError if attempts.size == 1

        double(success?: attempts.size == 3, status: 503, headers: { "retry-after" => "1" })
      end
      3.times do
        db[:outbox_events].update(available_at: Time.now - 1)
        Outbox.new(db).dispatch(adapter)
      end
      expect(attempts).to(eq([id, id, id]))
      expect(db[:delivery_attempts].order(:id).select_map(:outcome)).to(eq(["pending", "pending", "delivered"]))
    end

    it "persists delivery failures, delays retries and supports replay with a stable ID" do
      post path, JSON.generate(record)
      id = db[:outbox_events].get(:id)
      outbox = Outbox.new(db)
      allow(webhook).to(receive(:deliver).and_raise(RuntimeError))
      outbox.dispatch(webhook)
      expect(outbox.dispatch(webhook)).to(be(false))
      db[:outbox_events].update(available_at: Time.now - 1)
      allow(webhook).to(receive(:deliver).and_raise(ArgumentError))
      outbox.dispatch(webhook)
      expect(outbox.replay(id)).to(be(true))
      expect(outbox.replay(id)).to(be(false))
      allow(webhook).to(receive(:deliver))
      allow(RackApi).to(receive(:settings).and_return(settings))
      allow(RackApi::Integrations::Webhook).to(receive(:new).and_return(webhook))
      DispatchOutboxJob.new.perform
      expect(webhook).to(have_received(:deliver).with(id, anything).exactly(3).times)
      expect(db[:delivery_attempts].order(:id).select_map(:outcome)).to(eq(["pending", "failed", "delivered"]))
      allow(settings).to(receive(:retention_days).and_return(1))
      db[:outbox_events].update(finished_at: Time.now - 172_800)
      CleanupJob.new.perform
      expect(db[:delivery_attempts].count).to(eq(0))
      expect(db[:records].count).to(eq(1))
    end

    it "stores the replay version and emits a single event" do
      cached = nil
      allow(settings).to(receive(:idempotency_ttl).and_return(30))
      allow(RackApi::Middleware::Traffic).to(receive(:redis)) do |command, *args|
        command == "SET" ? cached : cached = args[-2]
      end
      header "Idempotency-Key", "stable"
      2.times do
        post path, JSON.generate(record)
        check(201)
        expect(last_response["etag"]).to(eq('"1"'))
      end
      expect(last_response["Idempotency-Replayed"]).to(eq("true"))
      expect(db[:outbox_events].count).to(eq(1))
    end

    it "keeps a delivery leased while another worker polls" do
      post path, JSON.generate(record)
      outbox = Outbox.new(db)
      allow(webhook).to(receive(:deliver)) do
        expect(Outbox.new(db).dispatch(double("unused"))).to(be(false))
        raise RackApi::CircuitBreaker::Open
      end
      expect(outbox.dispatch(webhook)).to(be(false))
      expect(db[:outbox_events].get(:attempts)).to(eq(0))
      expect(db[:delivery_attempts].get(:outcome)).to(eq("deferred"))
    end

    it "hides connection failures and rejects strings that JSONB cannot store" do
      post path, JSON.generate(record.merge(payload: { list: ["a\0b"] }))
      check(422)
      allow(RackApi::Database).to(receive(:pool).and_raise(Sequel::DatabaseConnectionError, "private details"))
      get path
      check(503)
      expect(last_response.body + log_output.string).not_to(include("private details"))
    end

    it "reports database readiness without affecting liveness" do
      allow(Sidekiq).to(receive(:redis).and_return("PONG"))
      get "/health/ready"
      expect(last_response["X-Postgres-Status"]).to(eq("ok"))
      db.drop_table(:records)
      get "/health/ready"
      expect(last_response.status).to(eq(503))
      expect(last_response["X-Postgres-Status"]).to(eq("unavailable"))
      get "/health/live"
      expect(last_response.status).to(eq(200))
    end
  end
end
