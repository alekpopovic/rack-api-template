# frozen_string_literal: true

module RackApi
  module Logging
    class << self
      def redact(value)
        case value
        when Hash
          value.to_h { |key, child| [key, key.to_s.match?(/password|secret|token|authorization|api.?key|cookie|credential/i) ? "[FILTERED]" : redact(child)] }
        when Array
          value.map { |child| redact(child) }
        when String
          value.gsub(%r{(\w+://)[^/\s@]+@}, '\1[FILTERED]@').gsub(/Bearer [^\s,]+/i, "Bearer [FILTERED]")
        else
          value
        end
      end

      def build(settings, output: $stdout)
        Logger.new(output, level: settings.log_level).tap do |logger|
          logger.formatter = lambda do |severity, time, _program, message|
            fields = message.is_a?(Hash) ? message : { message: message.to_s }
            job_context = Sidekiq::Context.current.slice(:request_id, :jid, :class, :elapsed)
            JSON.generate(redact(fields.merge(job_context)).merge(timestamp: time.utc.iso8601(3), level: severity, app: settings.app_name)) + "\n"
          end
        end
      end
    end
  end
end
