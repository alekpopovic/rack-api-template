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
    unless access
      request.get_header("rack.logger").warn(event: "auth_failed", request_id: request.request_id)
      raise RackApi::Errors::RequestError.new("Invalid API key", status: 401, code: "API_KEY_ERROR")
    end
    client = access.client
    operation = "#{controller_path}##{action_name}"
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
    if settings.jwt_enabled
      RackApi::Integrations::Identity.configured.authorize!(request.authorization, :allowed?,
        { tenant_id: client, scope: scope }, policy: ScopePolicy)
    end
    RackApi::Deadline.remaining(request.env)
  end
end
