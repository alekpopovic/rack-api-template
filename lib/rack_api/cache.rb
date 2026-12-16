# frozen_string_literal: true

module RackApi
  class Cache
    BREAKER = CircuitBreaker.new
    LOCAL = Concurrent::Hash.new
    LOCK = Mutex.new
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

    SAMPLES = Concurrent::Hash.new
    class << self
      def tag_key(tenant, tag)
        "#{RackApi.settings.app_name}:tags:#{Digest::SHA256.hexdigest(JSON.generate([tenant, tag]))}"
      end

      def invalidate_tag(tenant, tag)
        redis("SET", tag_key(tenant, tag), SecureRandom.hex(16))
      end

      def warm(tenant, keys, ttl:, tags: [], &loader)
        keys.each { |key| new(tenant, key, tags: tags).fetch(ttl: ttl) { loader.call(key) } }
      end

      def inefficient
        LOCK.synchronize { SAMPLES.select { |_, sample| sample[:miss] >= 3 && sample[:hit] < sample[:miss] }.transform_values(&:dup) }
      end

      def redis(*args)
        BREAKER.call { command(*args) }
      rescue RedisClient::Error, ConnectionPool::TimeoutError, CircuitBreaker::Open
        nil
      end

      def command(*args)
        nodes = RackApi.settings.cache_nodes
        unless nodes.empty?
          require "redis-cluster-client"
          @cluster ||= RedisClient.cluster(nodes: nodes, timeout: 1).new_pool(size: RackApi.settings.max_threads)
          return @cluster.call(*args)
        end

        url = RackApi.settings.cache_url
        return Sidekiq.redis { |client| client.call(*args) } unless url

        @pool ||= RedisClient.config(url: url, timeout: 1).new_pool(size: RackApi.settings.max_threads)
        @pool.call(*args)
      end
    end

    def initialize(tenant, key, version: 1, tags: [])
      generations = tags.uniq.sort.map do |tag|
        value = Cache.redis("GET", Cache.tag_key(tenant, tag))
        [tag, value]
      end
      key = [key, generations] unless tags.empty?
      @name = "#{RackApi.settings.app_name}:cache:v3:{#{Digest::SHA256.hexdigest(JSON.generate([tenant, key, version]))}}"
      # Only immutable record versions can be reused without contacting Redis.
      @capacity = version.is_a?(Array) ? RackApi.settings.local_cache : 0
      @lock = "#{@name}:loading"
    end

    def invalidate
      LOCK.synchronize { LOCAL.delete(@name) }
      Cache.redis("DEL", @name, @lock)
    end

    def fetch(ttl:, stale: 30, negative_ttl: 5)
      ttl = 45 + @name[-5, 4].to_i(16) % 31 if ttl == :auto
      return yield if ttl.zero?

      if @capacity.positive?
        local = LOCK.synchronize { LOCAL[@name] }
        return cached(JSON.parse(local), "hit") if local && JSON.parse(local)["expires"] > Time.now.to_f
      end
      raw = Cache.redis("GET", @name)
      entry = JSON.parse(raw) if raw
      if entry && entry["expires"] > Time.now.to_f
        remember(raw)
        return cached(entry, "hit")
      end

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
      sample(:miss)
      ttl = [ttl, negative_ttl].min if data.nil?
      if acquired
        value = ActiveSupport::JSON.encode(expires: Time.now.to_f + ttl, data: data)
        stale = 0 if data.nil?
        remember(value)
        Cache.redis("EVAL", STORE, 2, @name, @lock, owner, value, ttl + stale)
      end
      data
    ensure
      Cache.redis("EVAL", RELEASE, 1, @lock, owner) if acquired && !value
    end

    private

    def sample(kind)
      LOCK.synchronize do
        id = @name[-17, 16]
        SAMPLES.shift if SAMPLES.size >= 256 && !SAMPLES.key?(id)
        (SAMPLES[id] ||= { hit: 0, miss: 0 })[kind] += 1
      end
    end

    def remember(value)
      return if @capacity.zero? || value.bytesize > 65_536

      LOCK.synchronize do
        LOCAL.shift while LOCAL.size >= @capacity
        LOCAL[@name] = value
      end
    end

    def cached(entry, kind)
      sample(:hit) if kind == "hit"
      COUNTS.fetch(kind).increment
      entry.fetch("data")
    end
  end
end
