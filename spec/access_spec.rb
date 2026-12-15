# frozen_string_literal: true

RSpec.describe(RackApi::Access, :http) do
  let(:key) { SecureRandom.hex(32) }
  let(:metadata) { { key: key, id: "read-only", role: "reader", scopes: ["examples:read"], rate_limit: 20 } }
  let(:settings) do
    settings_for("CLIENT_API_KEYS" => JSON.generate(shop: [metadata]), "CLIENT_LIMITS" => '{"shop":30}',
      "ENDPOINT_LIMITS" => '{"examples#show":10}')
  end

  it "applies tenant, key and endpoint quotas and requires both role and scope" do
    allow(RackApi::Middleware::Traffic).to(receive(:redis).and_return(1))
    header "Api-Key", key
    get "/examples"
    expect(last_response.status).to(eq(200))
    expect(RackApi::Middleware::Traffic).to(have_received(:redis).exactly(3).times)
    get "/api/v1/records"
    expect(last_response.status).to(eq(403))
    expect(json_body["errors"].first["code"]).to(eq("FORBIDDEN"))
    expect(log_output.string).not_to(include(key))
    metadata[:scopes] = ["*"]
    expect(described_class.new("shop", metadata.stringify_keys).allowed?("records:delete")).to(be(false))
  end

  it "revokes or expires a single key while preserving the tenant" do
    [metadata.merge(revoked: true), metadata.merge(expires_at: "2020-01-01T00:00:00Z")].each do |entry|
      other = SecureRandom.hex(32)
      config = settings_for("CLIENT_API_KEYS" => JSON.generate(shop: [entry, other])).validate_http!
      expect(config.client_for(key)).to(be_nil)
      expect(config.client_for(other)).to(eq("shop"))
    end
  end

  it "validates the permission configuration" do
    expect { settings_for("ENDPOINT_LIMITS" => '{"show":-1}') }.to(raise_error(ArgumentError))
    expect { settings_for("REDIS_SENTINELS" => "bad") }.to(raise_error(ArgumentError))
    settings = settings_for("REDIS_SENTINELS" => "redis://a:26379,redis://b:26379", "REDIS_URL" => "redis://primary")
    expect(settings.redis_options[:sentinels].size).to(eq(2))
    expect { settings_for("WEBHOOK_SUBSCRIPTIONS" => '{"invalid":{}}') }.to(raise_error(ArgumentError))
  end
end
