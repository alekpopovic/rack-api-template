# frozen_string_literal: true

RSpec.describe(ScopePolicy) do
  it "requires MFA and rejects the grant at its expiry" do
    claims = { "tenant_id" => "a", "scope" => "records:read" }
    rule = { "expires_at" => Time.now.to_i + 60, "mfa" => true }
    policy = described_class.new(claims, { tenant_id: "a", scope: "records:read", rule: rule })
    expect(policy.allowed?).to(be(false))
    claims["amr"] = ["mfa"]
    expect(policy.allowed?).to(be(true))
    rule["expires_at"] = Time.now.to_i
    expect(policy.allowed?).to(be(false))
  end
end

RSpec.describe("Traffic and privilege settings") do
  it "rejects invalid grants and negative rate limits" do
    [
      { "OIDC_RULES" => '{"write":{"mfa":"yes"}}' },
      { "OIDC_RULES" => '{"read":{"expires_at":"later"}}' },
      { "RATE_LIMIT_TIERS" => '{"free":-1}' },
      { "RATE_LIMIT_SUBJECT" => "-1" },
    ].each { |env| expect { settings_for(env) }.to(raise_error(ArgumentError)) }
  end
end
