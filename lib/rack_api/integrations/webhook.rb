# frozen_string_literal: true

require "openssl"

module RackApi
  module Integrations
    class Webhook
      BREAKERS = Concurrent::Map.new

      class RetryLater < RuntimeError
        attr_reader :delay

        def initialize(value)
          @delay = if value.to_s.match?(/\A\d+\z/)
            value.to_i
          else
            (Time.httpdate(value.to_s) - Time.now).ceil
          end
          @delay = @delay.clamp(1, 86_400)
          super("Webhook deferred")
        rescue ArgumentError
          @delay = 60
          super("Webhook deferred")
        end
      end

      def initialize(url: ENV.fetch("WEBHOOK_URL"), secret: ENV.fetch("WEBHOOK_SECRET"), previous_secret: ENV["WEBHOOK_PREVIOUS_SECRET"])
        require "faraday"
        uri = URI.parse(url)
        raise ArgumentError, "Configure an HTTPS webhook" unless uri.is_a?(URI::HTTPS) && uri.host && !uri.userinfo
        raise ArgumentError, "Invalid webhook secret" if secret.bytesize < 32

        raise ArgumentError, "Invalid previous secret" if previous_secret && previous_secret.bytesize < 32

        @breaker = BREAKERS.compute_if_absent(url) { CircuitBreaker.new }
        @previous_secret = previous_secret
        @secret = secret
        ssl = ENV["WEBHOOK_CA_FILE"] ? { ca_file: ENV.fetch("WEBHOOK_CA_FILE") } : {}
        @http = Faraday.new(url: url, ssl: ssl, request: { open_timeout: 2, timeout: 5 })
      end

      def deliver(event_id, data)
        @breaker.call { post(event_id, data) }
      end

      private

      def post(event_id, data)
        body = JSON.generate(id: event_id, data: data)
        timestamp = Time.now.to_i.to_s
        signature = OpenSSL::HMAC.hexdigest("SHA256", @secret, "#{timestamp}.#{body}")
        headers = { "Content-Type" => "application/json", "X-Timestamp" => timestamp,
          "X-Signature" => signature, "Idempotency-Key" => event_id }
        if @previous_secret
          headers["X-Previous-Signature"] = OpenSSL::HMAC.hexdigest("SHA256", @previous_secret, "#{timestamp}.#{body}")
        end
        result = @http.post(nil, body, headers)
        return if result.success?

        raise ArgumentError, "Webhook rejected" if (400..499).cover?(result.status) && ![408, 429].include?(result.status)

        raise RetryLater, result.headers["retry-after"] if result.headers["retry-after"]

        raise "Webhook delivery failed"
      end
    end
  end
end
