# frozen_string_literal: true

module RackApi
  module Middleware
    class RequestContext
      FILTERED_PARAMETERS = [:password, :password_confirmation, :token, :secret, :api_key, :authorization].freeze

      def initialize(app, settings:, logger:, metrics: Metrics.new(settings))
        @app = ErrorHandler.new(app)
        @settings = settings
        @metrics = metrics
        @logger = logger
      end

      def problem(env, status, headers, original)
        buffer = +""
        original.each { |part| buffer << part }
        payload = JSON.parse(buffer)
        language = env["HTTP_ACCEPT_LANGUAGE"].to_s.start_with?("sr") ? "sr" : "en"
        titles = { 400 => "Neispravan zahtev", 401 => "Potrebna je prijava", 403 => "Zabranjen pristup",
          404 => "Nije pronađeno", 422 => "Neispravni podaci", 429 => "Previše zahteva" }
        title = language == "sr" ? titles.fetch(status, "Greška") : Rack::Utils::HTTP_STATUS_CODES.fetch(status, "Error")
        data = payload.merge(type: "about:blank", title: title, status: status)
        [headers.except("content-length").merge("content-type" => "application/problem+json", "content-language" => language,
          "cache-control" => "no-store"), [JSON.generate(data)]]
      ensure
        original.close if original.respond_to?(:close)
      end

      def call(env)
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        allocations = GC.stat(:total_allocated_objects)
        supplied_id = env["HTTP_X_REQUEST_ID"].to_s
        request_id = supplied_id.ascii_only? && supplied_id.match?(/\A[a-zA-Z0-9_-]{1,64}\z/) ? supplied_id : SecureRandom.uuid
        env["action_dispatch.request_id"] = request_id
        env["action_dispatch.parameter_filter"] = FILTERED_PARAMETERS
        env["action_dispatch.logger"] = @logger
        env["rack.logger"] = @logger
        env["rack_api.settings"] = @settings

        env["rack_api.deadline"] = started + @settings.timeout_ms.fdiv(1000)
        previous = Thread.current[:rack_sql]
        previous_selects = Thread.current[:rack_selects]
        Thread.current[:rack_selects] = Hash.new(0)
        Thread.current[:rack_sql] = 0
        status, headers, body = @metrics.track do
          Sidekiq::Context.with(request_id: request_id) do
            Telemetry.trace("http", { "traceparent" => env["HTTP_TRACEPARENT"] }.compact) do
              trace_id = OpenTelemetry::Trace.current_span.context.hex_trace_id if defined?(OpenTelemetry::Trace)
              env["rack_api.trace"] = trace_id if trace_id && !trace_id.match?(/\A0+\z/)
              @app.call(env)
            end
          end
        end
        if status >= 400 && headers["content-type"].to_s.start_with?("application/json") && body.respond_to?(:each) &&
            env["HTTP_ACCEPT"].to_s.split(",").map(&:strip).include?("application/problem+json")
          headers, body = problem(env, status, headers, body)
        end
        Access.audit(env, status)
        Plugins.emit(status: status, duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(2))
        if @settings.deprecation && env["PATH_INFO"].start_with?("/api/v1/")
          headers = headers.merge("deprecation" => @settings.deprecation, "sunset" => @settings.sunset)
        end
        route = env["action_dispatch.request.path_parameters"] || {}
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        RequestLog.record(env, status, elapsed) if @settings.admin_enabled
        repeated = Thread.current[:rack_selects].values.max.to_i
        @logger.warn(event: "possible_n_plus_one", request_id: request_id, count: repeated) if repeated >= 8
        if Thread.current[:rack_sql] > @settings.query_budget
          @logger.warn(event: "query_budget_exceeded", request_id: request_id, count: Thread.current[:rack_sql])
        end
        @metrics.client(env["rack_api.client"]) if env["rack_api.client"]
        @metrics.observe(status, elapsed, "#{route[:controller]}##{route[:action]}", Thread.current[:rack_sql]) unless %w[/health /health/live /health/ready /metrics /metrics/].include?(env["PATH_INFO"])
        if %w[POST PUT PATCH DELETE].include?(env["REQUEST_METHOD"])
          @logger.info(event: "audit", client: env["rack_api.client"], action: env.dig("action_dispatch.request.path_parameters", :action),
            method: env["REQUEST_METHOD"], request_id: request_id, status: status)
        end
        headers = headers.merge("x-request-id" => request_id, "x-content-type-options" => "nosniff")
        headers["referrer-policy"] = "no-referrer"
        headers["x-frame-options"] = "DENY"
        headers["cache-control"] ||= "no-store" if headers["content-type"].to_s.start_with?("application/json")
        @logger.info(event: "http_request", request_id: request_id, method: env["REQUEST_METHOD"],
          operation: env["rack_api.operation"], trace_id: env["rack_api.trace"], repeated_selects: repeated,
          process_allocations: GC.stat(:total_allocated_objects) - allocations,
          path: env["PATH_INFO"].to_s.encode("UTF-8", invalid: :replace, undef: :replace)[0, 512],
          status: status, sql_queries: Thread.current[:rack_sql], duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round(2))
        [status, headers, body]
      ensure
        Thread.current[:rack_selects] = previous_selects
        Thread.current[:rack_sql] = previous
      end
    end
  end
end
