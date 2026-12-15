# frozen_string_literal: true

class ScopePolicy
  def initialize(claims, resource)
    @claims = claims
    @resource = resource
  end

  def allowed?
    @claims["tenant_id"] == @resource.fetch(:tenant_id) && @claims["scope"].to_s.split.include?(@resource.fetch(:scope))
  end
end
