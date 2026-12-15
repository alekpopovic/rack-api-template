# frozen_string_literal: true

require "rack/cors"

module RackApi
  module Application
    class << self
      def build(settings: RackApi.settings, logger: RackApi.logger)
        settings.validate_http!
        router = Router.build
        dashboard = Dashboard.build(settings) if settings.sidekiq_web_enabled?
        Rack::Builder.new do
          use(Rack::Head)
          use(Middleware::RequestContext, settings: settings, logger: logger)
          map("/metrics") { run(Metrics.new(settings)) } unless settings.metrics_token.empty?
          map("/sidekiq") { run(dashboard) } if dashboard
          map("/") do
            use(Rack::Cors) do
              allow do
                origins(*settings.cors_origins)
                resource("*", headers: ["Content-Type", "Api-Key", "X-Request-ID", "Idempotency-Key", "Authorization"],
                  expose: ["X-Request-ID", "Retry-After", "Idempotency-Replayed"], methods: [:get, :post, :options, :head])
              end
            end
            use(Middleware::ErrorHandler)
            use(Middleware::Traffic)
            use(Documentation) if settings.docs_enabled
            use(Middleware::JsonBody, max_bytes: settings.max_request_bytes)
            run(router)
          end
        end.to_app
      end
    end
  end
end
