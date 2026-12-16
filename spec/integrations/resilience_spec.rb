# frozen_string_literal: true

if ENV["BUNDLE_WITH"].to_s.include?("integrations")
  require "aws-sdk-s3"
  require "jwt"
  require "sequel"

  RSpec.describe("Adapter recovery and isolation") do
    before do
      allow(ENV).to(receive(:fetch).and_call_original)
    end

    it "detects a writable standby, drops stale connections and falls back on reader failure" do
      db = RackApi::Database.dup
      db.instance_variable_set(:@pool, nil)
      db.instance_variable_set(:@reader, nil)
      allow(ENV).to(receive(:fetch).with("DATABASE_URL").and_return("primary"))
      allow(RackApi.settings).to(receive(:standbys).and_return(["backup"]))
      primary = double("Standby", fetch: [{ read_only: "on" }])
      expect(primary).to(receive(:disconnect))
      writer = double("Writer", fetch: [{ read_only: "off" }])
      expect(db).to(receive(:connect).with("primary").and_return(primary))
      expect(db).to(receive(:connect).with("backup").and_return(writer))
      expect(db.pool).to(eq(writer))
      expect(db.pool).to(eq(writer))
      reader = double("Reader", get: 1)
      expect(db).to(receive(:connect).with("reader").once.and_return(reader))
      allow(reader).to(receive(:test_connection).and_return(true))
      expect(db.reader("reader", writer)).to(eq(reader))
      allow(reader).to(receive(:test_connection).and_raise(Sequel::DatabaseDisconnectError))
      expect(db.reader("reader", writer)).to(eq(writer))
      expect { db.with_connection { raise Sequel::DatabaseDisconnectError } }.to(raise_error(RackApi::Errors::RequestError))
      allow(db).to(receive(:connect).and_raise(Sequel::DatabaseConnectionError))
      expect { db.writer }.to(raise_error(RackApi::Errors::RequestError))
      allow(RackApi.settings).to(receive(:standbys).and_return([]))
      allow(db).to(receive(:connect).and_raise(LoadError))
      expect { db.with_connection {} }.to(raise_error(RackApi::Errors::RequestError))
    end

    it "retries one discovery timeout and refuses insecure key addresses" do
      discovery = RackApi::Integrations::Discovery.new("https://identity.test")
      http = double("HTTP", max_retries: 0)
      allow(http).to(receive(:max_retries=))
      response = Net::HTTPOK.new("1.1", "200", "OK")
      allow(response).to(receive(:body).and_return('{"keys":[]}'))
      allow(Net::HTTP).to(receive(:start).and_yield(http))
      attempts = 0
      allow(http).to(receive(:get) do
        attempts += 1
        raise Net::ReadTimeout if attempts == 1

        response
      end)
      expect(discovery.send(:read, "https://identity.test/keys")).to(eq("keys" => []))
      expect(attempts).to(eq(2))
      expect { discovery.send(:read, "http://identity.test") }.to(raise_error(JWT::DecodeError))
    end

    it "only aborts old multipart uploads and reports object versions" do
      client = Aws::S3::Client.new(stub_responses: true)
      client.stub_responses(:list_multipart_uploads, uploads: [1, 900_000].map do |age|
        { key: "managed/a/image", upload_id: age.to_s, initiated: Time.now - age }
      end)
      client.stub_responses(:list_object_versions, versions: [{ key: "managed/a/image", version_id: "a", size: 120 }])
      files = RackApi::Files.new("a", bucket: "test-bucket", client: client)
      expect(files.versions.first).to(include(version: "a", size: 120))
      expect(files.abandoned).to(eq(1))
      expect(files.abandoned(commit: true)).to(eq(1))
      expect(client.api_requests.count { |item| item[:operation_name] == :abort_multipart_upload }).to(eq(1))
      expect { files.send(:run!, "false") }.to(raise_error(RuntimeError))
    end

    it "confines billing requests to the mapped customer" do
      allow(ENV).to(receive(:fetch).with("BILLING_RETURN_URL").and_return("https://example.test"))
      sessions = double("Sessions")
      client = double("Stripe", sessions: sessions)
      allow(client).to(receive_messages(checkout: client, billing_portal: client, billing: client, meter_events: client, invoices: client))
      settings = double("Settings", customers: { "one" => "customer" }, prices: { "pro" => "price" })
      billing = RackApi::Billing.new(settings, client: client)
      expect(sessions).to(receive(:create).with(hash_including(customer: "customer", discounts: [{ coupon: "new" }],
        subscription_data: { trial_period_days: 7 })).and_return(double(url: "checkout")))
      expect(billing.checkout("one", "pro", trial: 7, coupon: "new")).to(eq("checkout"))
      expect(sessions).to(receive(:create).with(hash_including(customer: "customer")).and_return(double(url: "portal")))
      expect(billing.portal("one")).to(eq("portal"))
      expect(client).to(receive(:create).with(hash_including(identifier: "one-day")))
      billing.meter("one", 42, "day")
      expect(client).to(receive(:list).with(customer: "customer").and_return(double(data: [{ status: "paid", private: true }])))
      expect(billing.invoices("one")).to(eq([{ status: "paid" }]))
      expect { billing.portal("two") }.to(raise_error(KeyError))
    end

    it "publishes to the personal channel and surfaces unsuccessful deliveries" do
      client = double("Realtime")
      allow(ENV).to(receive(:fetch).with("CENTRIFUGO_HTTP_API_KEY").and_return(SecureRandom.hex))
      channel = RackApi::Realtime.new("demo", "user")
      expect(client).to(receive(:post) do |_, payload, _|
        expect(JSON.parse(payload).fetch("channel")).to(start_with("personal:"))
        double(success?: true, body: '{"result":{}}')
      end)
      expect(channel.notify({}, connection: client)).to(be(true))
      allow(client).to(receive(:post).and_return(double(success?: false)))
      expect { channel.notify({}, connection: client) }.to(raise_error(RuntimeError))
    end

    it "keeps event acknowledgements after delivery and reads lag from both adapters" do
      js = double("JetStream", find_stream_name_by_subject: "stream", consumer_info: double(num_pending: 3))
      bus = RackApi::EventBus.new(nil, group: "sync", schemas: { ["record", 1] => ->(_) { true } }, jetstream: js)
      expect(bus.lag).to(eq(3))
      expect(js).to(receive(:publish).with(anything, anything))
      bus.publish("record", "demo", {}, id: "one")
      msg = double("Message", data: '{"id":"one"}')
      allow(js).to(receive(:pull_subscribe).and_return(double(fetch: [msg])))
      expect(bus).to(receive(:deliver).ordered)
      expect(msg).to(receive(:ack).ordered)
      bus.poll
      redis = double("Redis")
      allow(Sidekiq).to(receive(:redis).and_yield(redis))
      allow(redis).to(receive(:call).and_return([["name", "sync", "lag", 2]]))
      expect(RackApi::EventBus.new(nil, group: "sync", schemas: {}).lag["lag"]).to(eq(2))
    end
  end
end
