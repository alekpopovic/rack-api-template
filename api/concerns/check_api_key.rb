# frozen_string_literal: true

module CheckApiKey
  extend ActiveSupport::Concern

  included do
    before_action :check_api_key!, except: :not_found
  end

  private

  def check_api_key!
    RackApi::Deadline.remaining(request.env)
    settings = request.get_header("rack_api.settings")
    access = settings.access_for(request.headers["Api-Key"].to_s)
    if !access && settings.managed_keys
      secret = request.headers["Api-Key"].to_s
      token = request.authorization.to_s[/\ABearer ([0-9a-f]{64})\z/, 1] if settings.oauth && secret.empty?
      if token
        id = RackApi::Middleware::Traffic.redis("GET", RackApi::TokenEndpoint.key(settings, token))
        access = RackApi::Database.with_connection { |db| RackApi::KeyStore.new(db, settings).lookup(id: id) } if id
      elsif secret.match?(/\A[0-9a-f]{64}\z/)
        access = RackApi::Database.with_connection { |db| RackApi::KeyStore.new(db, settings).lookup(secret: secret) }
      end
    end
    unless access
      request.get_header("rack.logger").warn(event: "auth_failed", request_id: request.request_id)
      raise RackApi::Errors::RequestError.new("Invalid API key", status: 401, code: "API_KEY_ERROR")
    end
    client = access.client
    if (settings.dedicated_tenant && client != settings.dedicated_tenant) || !settings.allowed_ip?(client, request.get_header("REMOTE_ADDR"))
      raise RackApi::Errors::RequestError.new("Forbidden", status: 403, code: "FORBIDDEN")
    end
    operation = "#{controller_path}##{action_name}"
    budget = settings.operation_timeouts[operation]
    if budget
      start = request.get_header("rack_api.deadline") - settings.timeout_ms.fdiv(1000)
      request.set_header("rack_api.deadline", start + [budget, settings.timeout_ms].min.fdiv(1000))
      RackApi::Deadline.remaining(request.env)
    end
    scope = RackApi::Access.scope(controller_name, action_name)
    request.set_header("rack_api.client", client)
    request.set_header("rack_api.key", access)
    request.set_header("rack_api.operation", operation)
    traffic = RackApi::Middleware::Traffic
    traffic.limit!(settings, "client", client, settings.client_limits.fetch(client, settings.client_limit))
    traffic.limit!(settings, "key", "#{client}:#{access.id}", access.limit) if access.limit
    traffic.limit!(settings, operation, client, settings.endpoint_limits.fetch(operation, 0))
    unless access.allowed?(scope)
      raise RackApi::Errors::RequestError.new("Forbidden", status: 403, code: "FORBIDDEN")
    end
    if settings.jwt_enabled && (!token || settings.claim_rules.key?(scope))
      claims = RackApi::Integrations::Identity.configured.authorize!(request.authorization, :allowed?,
        { tenant_id: client, scope: scope, rule: settings.claim_rules[scope] }, policy: ScopePolicy)
      request.set_header("rack_api.scopes", claims["scope"].to_s.split)
      request.set_header("rack_api.subject", [claims.fetch("iss"), claims.fetch("sub")])
    end
    if (subject = request.get_header("rack_api.subject"))
      traffic.limit!(settings, "subject", JSON.generate([client, subject]), settings.subject_limit)
    end
    plan = settings.plan(client)
    if plan
      traffic.limit!(settings, "tier", client, settings.tier_limits.fetch(plan.tier, 0))
      plan.charge(settings.app_name)
    end
    RackApi::Deadline.remaining(request.env)
  end
end
