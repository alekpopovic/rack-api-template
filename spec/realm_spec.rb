# frozen_string_literal: true

require_relative "../modules/auth/realm"

RSpec.describe(ScopePolicy) do
  it "requires tenant, verified email, team and realm role" do
    rule = { "verified" => true, "team" => "/teams/ops", "role" => "manager" }
    resource = { tenant_id: "org", scope: "records:read", rule: rule }
    claims = { "tenant_id" => "org", "scope" => "records:read", "email_verified" => true,
      "teams" => ["/teams/ops"], "realm_access" => { "roles" => ["manager"] } }
    expect(described_class.new(claims, resource).allowed?).to(be(true))
    claims.each_key { |key| expect(described_class.new(claims.except(key), resource).allowed?).to(be(false)) }
    realm = Realm.build("org", "https://example.org", ["records:read"], "github" => {})
    expect(realm.fetch(:revokeRefreshToken)).to(be(true))
    expect(realm.fetch(:identityProviders).first[:trustEmail]).to(be(false))
  end
end
