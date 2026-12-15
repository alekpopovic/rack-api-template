# frozen_string_literal: true

module RackApi
  class Cache
    COUNTS = %w[hit miss stale].to_h { |key| [key, Concurrent::AtomicFixnum.new] }.freeze
    STORE = <<~LUA
      if redis.call("GET", KEYS[2]) ~= ARGV[1] then return 0 end
      redis.call("SET", KEYS[1], ARGV[2], "EX", ARGV[3])
      return redis.call("DEL", KEYS[2])
    LUA
    RELEASE = <<~LUA
      if redis.call("GET",KEYS[1]) == ARGV[1] then return redis.call("DEL",KEYS[1]) end
      return 0
    LUA

    class << self
      def redis(*args)
        url = RackApi.settings.cache_url
        return Sidekiq.redis { |client| client.call(*args) } unless url

        @pool ||= RedisClient.config(url: url, timeout: 1).new_pool(size: RackApi.settings.max_threads)
        @pool.call(*args)
      rescue RedisClient::Error, ConnectionPool::TimeoutError
        nil
      end
    end

    def initialize(tenant, key, version: 1)
      @name = "#{RackApi.settings.app_name}:cache:v2:#{tenant}:#{Digest::SHA256.hexdigest(JSON.generate([key, version]))}"
      @lock = "#{@name}:loading"
    end

    def invalidate
      Cache.redis("DEL", @name, @lock)
    end

    def fetch(ttl:, stale: 30)
      return yield if ttl.zero?

      raw = Cache.redis("GET", @name)
      entry = JSON.parse(raw) if raw
      return cached(entry, "hit") if entry && entry["expires"] > Time.now.to_f

      owner = SecureRandom.uuid
      acquired = Cache.redis("SET", @lock, owner, "NX", "EX", 15)
      unless acquired
        return cached(entry, "stale") if entry

        10.times do
          sleep(0.02)
          value = Cache.redis("GET", @name)
          return cached(JSON.parse(value), "hit") if value
        end
      end
      COUNTS.fetch("miss").increment
      data = yield
      if acquired
        value = ActiveSupport::JSON.encode(expires: Time.now.to_f + ttl, data: data)
        Cache.redis("EVAL", STORE, 2, @name, @lock, owner, value, ttl + stale)
      end
      data
    ensure
      Cache.redis("EVAL", RELEASE, 1, @lock, owner) if acquired && !value
    end

    private

    def cached(entry, kind)
      COUNTS.fetch(kind).increment
      entry.fetch("data")
    end
  end
end
