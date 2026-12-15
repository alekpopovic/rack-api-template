# frozen_string_literal: true

module RackApi
  module Middleware
    class RequestContext
      FILTERED_PARAMETERS = [:password, :password_confirmation, :token, :secret, :api_key, :authorization].freeze

      def initialize(app, settings:, logger:)
        @app = ErrorHandler.new(app)
        @settings = settings
        @metrics = Metrics.new(settings)
        @logger = logger
      end

      def call(env)
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        supplied_id = env["HTTP_X_REQUEST_ID"].to_s
        request_id = supplied_id.ascii_only? && supplied_id.match?(/\A[a-zA-Z0-9_-]{1,64}\z/) ? supplied_id : SecureRandom.uuid
        env["action_dispatch.request_id"] = request_id
        env["action_dispatch.parameter_filter"] = FILTERED_PARAMETERS
        env["action_dispatch.logger"] = @logger
        env["rack.logger"] = @logger
        env["rack_api.settings"] = @settings

        env["rack_api.deadline"] = started + @settings.timeout_ms.fdiv(1000)
        status, headers, body = Sidekiq::Context.with(request_id: request_id) do
          Telemetry.trace("http", { "traceparent" => env["HTTP_TRACEPARENT"] }.compact) { @app.call(env) }
        end
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        @metrics.observe(status, elapsed) unless %w[/health /health/live /health/ready /metrics /metrics/].include?(env["PATH_INFO"])
        if %w[POST PUT PATCH DELETE].include?(env["REQUEST_METHOD"])
          @logger.info(event: "audit", client: env["rack_api.client"], action: env.dig("action_dispatch.request.path_parameters", :action),
            method: env["REQUEST_METHOD"], request_id: request_id, status: status)
        end
        headers = headers.merge("x-request-id" => request_id, "x-content-type-options" => "nosniff")
        headers["referrer-policy"] = "no-referrer"
        headers["x-frame-options"] = "DENY"
        headers["cache-control"] ||= "no-store" if headers["content-type"].to_s.start_with?("application/json")
        @logger.info(event: "http_request", request_id: request_id, method: env["REQUEST_METHOD"],
          path: env["PATH_INFO"].to_s.encode("UTF-8", invalid: :replace, undef: :replace)[0, 512],
          status: status, duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(2))
        [status, headers, body]
      end
    end
  end
end
