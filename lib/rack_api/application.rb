# frozen_string_literal: true

require "rack/cors"

module RackApi
  module Application
    class << self
      def build(settings: RackApi.settings, logger: RackApi.logger)
        settings.validate_http!
        router = Router.build(settings)
        dashboard = Dashboard.build(settings) if settings.sidekiq_web_enabled?
        metrics = Metrics.new(settings)
        Rack::Builder.new do
          use(Rack::Head)
          use(Middleware::RequestContext, metrics: metrics, settings: settings, logger: logger)
          map("/metrics") { run(metrics) } unless settings.metrics_token.empty?
          map("/sidekiq") { run(dashboard) } if dashboard
          map("/") do
            use(Rack::Cors) do
              allow do
                origins(*settings.cors_origins)
                resource("*", headers: ["Content-Type", "Api-Key", "X-Request-ID", "Idempotency-Key", "Authorization", "If-Match"],
                  expose: ["X-Request-ID", "Retry-After", "Idempotency-Replayed", "ETag", "Deprecation", "Sunset", "X-Postgres-Status"], methods: [:get, :post, :put, :patch, :delete, :options, :head])
              end
            end
            use(Middleware::ErrorHandler)
            use(Middleware::Traffic)
            use(Documentation, settings: settings) if settings.docs_enabled
            use(Middleware::JsonBody, max_bytes: settings.max_request_bytes)
            run(router)
          end
        end.to_app
      end
    end
  end
end
