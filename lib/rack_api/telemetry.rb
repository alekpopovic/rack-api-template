# frozen_string_literal: true

module RackApi
  module Telemetry
    class << self
      def setup
        unless ENV["SENTRY_DSN"].to_s.empty?
          require "sentry-ruby"
          Sentry.init do |config|
            config.send_default_pii = false
            config.breadcrumbs_logger = []
          end
        end
        return if ENV["OTEL_EXPORTER_OTLP_ENDPOINT"].to_s.empty?

        require "opentelemetry/sdk"
        require "opentelemetry/exporter/otlp"
        OpenTelemetry::SDK.configure { |config| config.service_name = RackApi.settings.app_name }
        @tracer = OpenTelemetry.tracer_provider.tracer("rack_api")
      end

      def report(error, request_id)
        Sentry.capture_message(error.class.name, level: :error, tags: { request_id: request_id }) if defined?(Sentry)
      rescue StandardError
        RackApi.logger.warn(event: "error_reporting_failed")
      end

      def inject(carrier)
        OpenTelemetry.propagation.inject(carrier) if @tracer
      end

      def span(name, &block)
        return yield unless @tracer

        @tracer.in_span(name, record_exception: false, &block)
      end

      def trace(name, carrier)
        return yield unless @tracer

        context = OpenTelemetry.propagation.extract(carrier.slice("traceparent", "tracestate"))
        OpenTelemetry::Context.with_current(context) do
          @tracer.in_span(name, record_exception: false) { yield }
        end
      end
    end
  end
end
