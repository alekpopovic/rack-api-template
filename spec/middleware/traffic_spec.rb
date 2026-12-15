# frozen_string_literal: true

RSpec.describe(RackApi::Middleware::Traffic, :http) do
  it "allows two overlapping client keys and rejects duplicates" do
    keys = ["a" * 32, "b" * 32]
    config = settings_for("CLIENT_API_KEYS" => JSON.generate(shop: keys)).validate_http!
    keys.each { |key| expect(config.client_for(key)).to(eq("shop")) }
    expect(config.client_for("revoked")).to(be_nil)
    expect { settings_for("CLIENT_API_KEYS" => JSON.generate(shop: keys * 2)).validate_http! }.to(raise_error(ArgumentError))
    expect { settings_for("CLIENT_API_KEYS" => "{").validate_http! }.to(raise_error(ArgumentError))
  end

  it "rejects invalid settings" do
    %w[REDIS_POOL_TIMEOUT REQUEST_TIMEOUT_MS RATE_LIMIT_IP RATE_LIMIT_CLIENT IDEMPOTENCY_TTL DOCS_ENABLED METRICS_TOKEN].each do |name|
      expect { settings_for(name => "-1") }.to(raise_error(ArgumentError))
    end
  end

  it "checks deadline budgets" do
    expect { RackApi::Deadline.remaining("rack_api.deadline" => 0) }.to(raise_error(RackApi::Errors::RequestError))
  end

  context "with limits" do
    let(:settings) { settings_for("RATE_LIMIT_CLIENT" => "1", "RATE_LIMIT_IP" => "2") }

    it "uses separate counters and sends Retry-After" do
      authorize_api
      allow(described_class).to(receive(:redis).and_return(1, 1, 2, 2))
      get "/examples"
      expect(last_response.status).to(eq(200))
      get "/examples"
      expect(last_response.status).to(eq(429))
      expect(last_response["retry-after"]).to(eq("60"))
    end

    it "fails closed when Redis is down but preserves liveness" do
      allow(Sidekiq).to(receive(:redis).and_raise(RedisClient::CannotConnectError))
      get "/examples"
      expect(last_response.status).to(eq(503))
      get "/health/live"
      expect(last_response.status).to(eq(200))
    end
  end

  context "with replay" do
    let(:settings) { settings_for("IDEMPOTENCY_TTL" => "60") }

    it "replays successful requests with a fresh ID and rejects mismatches" do
      cached = nil
      allow(described_class).to(receive(:redis)) do |command, *args|
        command == "SET" ? cached : cached = args[-2]
      end
      authorize_api
      header "Content-Type", "application/json"
      header "Idempotency-Key", "sample"
      path = "/api/v1/examples/validate"
      body = JSON.generate(email: "test@example.com", password: "redacted")
      post path, body
      expect(last_response.status).to(eq(200))
      expect(cached).not_to(include("redacted"))
      original = json_body["meta"]
      post path, body
      expect(last_response["idempotency-replayed"]).to(eq("true"))
      expect(json_body["meta"]).not_to(eq(original))
      post path, "{}"
      expect(last_response.status).to(eq(409))
      header "Idempotency-Key", "bad key"
      post path, "{}"
      expect(last_response.status).to(eq(400))
    end
  end
end
