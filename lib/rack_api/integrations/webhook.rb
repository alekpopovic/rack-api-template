# frozen_string_literal: true

require "openssl"

module RackApi
  module Integrations
    class Webhook
      BREAKER = CircuitBreaker.new

      def initialize(url: ENV.fetch("WEBHOOK_URL"), secret: ENV.fetch("WEBHOOK_SECRET"))
        require "faraday"
        uri = URI.parse(url)
        raise ArgumentError, "Configure an HTTPS webhook" unless uri.is_a?(URI::HTTPS) && uri.host && !uri.userinfo
        raise ArgumentError, "Invalid webhook secret" if secret.bytesize < 32

        @secret = secret
        @http = Faraday.new(url: url, request: { open_timeout: 2, timeout: 5 })
      end

      def deliver(event_id, data)
        BREAKER.call { post(event_id, data) }
      end

      private

      def post(event_id, data)
        body = JSON.generate(id: event_id, data: data)
        timestamp = Time.now.to_i.to_s
        signature = OpenSSL::HMAC.hexdigest("SHA256", @secret, "#{timestamp}.#{body}")
        result = @http.post(nil, body, { "Content-Type" => "application/json", "X-Timestamp" => timestamp,
          "X-Signature" => signature, "Idempotency-Key" => event_id })
        return if result.success?

        raise ArgumentError, "Webhook rejected" if (400..499).cover?(result.status) && ![408, 429].include?(result.status)

        raise "Webhook delivery failed"
      end
    end
  end
end
