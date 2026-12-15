# frozen_string_literal: true

class ApplicationController < ActionController::API
  include RenderResponse
  include CheckApiKey
  include Idempotency
  include HandleHttpErrors

  def not_found
    render_error([{ code: "NOT_FOUND_ERROR", message: "Route not found" }], status: :not_found)
  end
end
