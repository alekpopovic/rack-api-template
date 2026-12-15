# frozen_string_literal: true

module Realm
  class << self
    def build(tenant, origin, scopes, providers = {})
      raise ArgumentError unless tenant.match?(/\A[\w-]{1,48}\z/) && origin.match?(%r{\Ahttps://[\w.-]+(:\d+)?\z})

      mappers = {
        "tenant" => ["oidc-hardcoded-claim-mapper", { "claim.name" => "tenant_id", "claim.value" => tenant, "jsonType.label" => "String" }],
        "teams" => ["oidc-group-membership-mapper", { "claim.name" => "teams", "full.path" => "true" }],
        "audience" => ["oidc-audience-mapper", { "included.custom.audience" => "rack-api" }],
      }
      {
        realm: tenant, enabled: true, registrationAllowed: true, loginWithEmailAllowed: true, verifyEmail: true,
        resetPasswordAllowed: true, rememberMe: false, revokeRefreshToken: true, refreshTokenMaxReuse: 0,
        accessTokenLifespan: 300, ssoSessionIdleTimeout: 1800, bruteForceProtected: true, sslRequired: "all",
        roles: { realm: %w[reader editor manager].map { |name| { name: name } } },
        groups: [{ name: "teams", subGroups: [{ name: "members" }] }],
        identityProviders: providers.map do |id, config|
          raise ArgumentError unless %w[google github microsoft].include?(id)

          { alias: id, providerId: id, enabled: true, trustEmail: false, config: config }
        end,
        webAuthnPolicyPasswordlessUserVerificationRequirement: "required",
        webAuthnPolicyPasswordlessRequireResidentKey: "Yes",
        clientScopes: scopes.map { |scope| { name: scope, protocol: "openid-connect", attributes: { "include.in.token.scope" => "true" } } },
        clients: [{ clientId: "rack-browser", publicClient: true, standardFlowEnabled: true, directAccessGrantsEnabled: false,
          optionalClientScopes: scopes, defaultClientScopes: %w[profile email roles], webOrigins: [origin],
          redirectUris: ["#{origin}/callback"], attributes: { "pkce.code.challenge.method" => "S256" },
          protocolMappers: mappers.map do |name, (type, config)|
            { name: name, protocol: "openid-connect", protocolMapper: type, config: config.merge("access.token.claim" => "true") }
          end }],
      }
    end
  end
end
