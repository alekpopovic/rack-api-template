# frozen_string_literal: true

if ENV["TEST_DATABASE_URL"] && ENV["BUNDLE_WITH"].to_s.include?("integrations")
  require "json_schemer"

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
