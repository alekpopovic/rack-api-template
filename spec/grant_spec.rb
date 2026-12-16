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
