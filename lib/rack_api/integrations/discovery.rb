# frozen_string_literal: true

require "net/http"

module RackApi
  module Integrations
    class Discovery
      def initialize(issuer)
        @issuer = issuer
        @breaker = CircuitBreaker.new
        @mutex = Mutex.new
        @keys = {}
        @refresh = 0
        @expires = 0
      end

      def key(kid)
        raise JWT::DecodeError unless kid.is_a?(String) && !kid.empty?

        @mutex.synchronize do
          now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          if now >= @refresh && (now >= @expires || !@keys.key?(kid))
            @refresh = now + 10
            document = read("#{@issuer.delete_suffix("/")}/.well-known/openid-configuration")
            raise JWT::DecodeError unless document["issuer"] == @issuer

            entries = read(document.fetch("jwks_uri")).fetch("keys")
            @keys = entries.each_with_object({}) do |item, keys|
              next unless item["kty"] == "RSA" && item.fetch("use", "sig") == "sig" && item.fetch("alg", "RS256") == "RS256"

              keys[item.fetch("kid")] = JWT::JWK.import(item).public_key
            end
            @expires = now + 300
          end
          raise JWT::DecodeError if now >= @expires

          @keys.fetch(kid)
        end
      rescue StandardError
        raise JWT::DecodeError, "Signing key unavailable", cause: nil
      end

      private

      def read(address)
        @breaker.call do
          attempts = 0
          begin
            download(address)
          rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET
            raise if attempts.positive?

            attempts += 1
            sleep(rand * 0.1)
            retry
          end
        end
      end

      def download(address)
        uri = URI.parse(address)
        raise JWT::DecodeError unless uri.is_a?(URI::HTTPS) && uri.host && !uri.userinfo

        Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 2, read_timeout: 3) do |http|
          http.max_retries = 0
          result = http.get(uri.request_uri)
          raise JWT::DecodeError unless result.is_a?(Net::HTTPSuccess)

          JSON.parse(result.body)
        end
      end
    end
  end
end
