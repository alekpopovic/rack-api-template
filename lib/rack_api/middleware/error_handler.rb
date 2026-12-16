# frozen_string_literal: true

module RackApi
  module Middleware
    class ErrorHandler
      def initialize(app)
        @app = app
      end

      def call(env)
        request_id = env.fetch("action_dispatch.request_id")
        @app.call(env)
      rescue Errors::RequestError => error
        response = error_response(env, error.status, error.code, error.message, request_id)
        response[1]["retry-after"] = "60" if error.status == 429
        response
      rescue ActionController::BadRequest, ActionDispatch::Http::Parameters::ParseError,
        Rack::QueryParser::ParameterTypeError, Rack::QueryParser::InvalidParameterError
        error_response(env, 400, "BAD_REQUEST_ERROR", "Invalid request", request_id)
      rescue StandardError => error
        # Exception messages may contain passwords or request bodies. Record the
        # class and source locations, and correlate using the request ID instead.
        Telemetry.report(error, request_id)
        env.fetch("rack.logger").error(event: "http_error", request_id: request_id, error_class: error.class.name,
          backtrace: error.backtrace&.first(10))
        error_response(env, 500, "INTERNAL_SERVER_ERROR", "Internal server error", request_id)
      end

      def error_response(env, status, code, message, request_id)
        [status, { "content-type" => "application/json", "cache-control" => "no-store" },
          [JSON.generate(Errors.payload(Locale.errors(env, [{ code: code, message: message }]), request_id))]]
      end
    end
  end
end
