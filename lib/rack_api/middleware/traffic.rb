# frozen_string_literal: true

module RackApi
  module Middleware
    class Traffic
      INCREMENT = <<~LUA
        local count = redis.call('INCR', KEYS[1])
        if count == 1 then redis.call('EXPIRE', KEYS[1], 60) end
        return count
      LUA

      class << self
        def redis(*args)
          Sidekiq.redis { |redis| redis.call(*args) }
        rescue RedisClient::Error, ConnectionPool::TimeoutError
          raise Errors::RequestError.new("Service unavailable", status: 503, code: "STORE_UNAVAILABLE")
        end

        def limit!(settings, scope, id, limit)
          return if limit.zero?

          key = "#{settings.app_name}:rate:#{scope}:#{Digest::SHA256.hexdigest(id)}"
          return if redis("EVAL", INCREMENT, 1, key) <= limit

          raise Errors::RequestError.new("Too many requests", status: 429, code: "RATE_LIMITED")
        end
      end

      def initialize(app)
        @app = app
        @busy = Concurrent::AtomicFixnum.new
      end

      def call(env)
        settings = env.fetch("rack_api.settings")
        return @app.call(env) if %w[/health /health/live /health/ready].include?(env["PATH_INFO"])

        active = @busy.increment
        begin
          if settings.maintenance || (settings.max_inflight.positive? && active > settings.max_inflight)
            raise Errors::RequestError.new("Service temporarily unavailable", status: 503, code: "BUSY")
          end
          Traffic.limit!(settings, "ip", env["REMOTE_ADDR"].to_s, settings.ip_limit)
          @app.call(env)
        ensure
          @busy.decrement
        end
      end
    end
  end
end
