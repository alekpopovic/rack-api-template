# frozen_string_literal: true

class ScopePolicy
  def initialize(claims, resource)
    @claims = claims
    @resource = resource
  end

  def allowed?
    return false unless @claims["tenant_id"] == @resource.fetch(:tenant_id) && @claims["scope"].to_s.split.include?(@resource.fetch(:scope))

    rule = @resource[:rule] || Hash.new
    return false if rule["expires_at"] && Time.now.to_i >= rule["expires_at"]
    return false if rule["mfa"] && !Array(@claims["amr"]).include?("mfa")
    return false if rule["verified"] && @claims["email_verified"] != true
    return false if rule["team"] && !Array(@claims["teams"]).include?(rule["team"])

    !rule["role"] || Array(@claims.dig("realm_access", "roles")).include?(rule["role"])
  end
end
