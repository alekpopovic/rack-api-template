# frozen_string_literal: true

RSpec.describe(RackApi::Operator, :http) do
  it "requires explicit operator membership and multifactor authentication" do
    roles = { "alice" => "reader" }
    claims = { "sub" => "alice", "amr" => ["mfa"] }
    expect(described_class::Policy.new(claims, roles).access?).to(be(true))
    expect(described_class::Policy.new(claims.except("amr"), roles).access?).to(be(false))
    expect(described_class::Policy.new(claims, {}).access?).to(be(false))
    config = settings_for("ADMIN_ENABLED" => "true", "ADMIN_SESSION_SECRET" => SecureRandom.hex(64),
      "ADMIN_SUBJECTS" => JSON.generate(roles), "OIDC_ISSUER" => "issuer", "OIDC_AUDIENCE" => "admin")
    config.validate_http!
    allow(RackApi::Integrations::Identity).to(receive(:configured).and_return(double(authorize!: claims)))
    client = Rack::MockRequest.new(RackApi::Admin.build(config))
    expect(client.post("/keys", "rack.logger" => logger).status).to(eq(403))
    expect(log_output.string).to(include("admin_login", "admin_denied"))
  end

  it "masks nested secrets in structured log events" do
    value = SecureRandom.hex
    logger.warn(headers: [{ authorization: value }], message: "Bearer #{value} redis://u:#{value}@host")
    expect(log_output.string).not_to(include(value))
  end
end
