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
    client = settings.client_for(request.headers["Api-Key"].to_s)
    unless client
      request.get_header("rack.logger").warn(event: "auth_failed", request_id: request.request_id)
      raise RackApi::Errors::RequestError.new("Invalid API key", status: 401, code: "API_KEY_ERROR")
    end
    request.set_header("rack_api.client", client)
    RackApi::Middleware::Traffic.limit!(settings, "client", client, settings.client_limit)
    RackApi::Deadline.remaining(request.env)
  end
end
