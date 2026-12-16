# frozen_string_literal: true

require "open3"

module RackApi
  class Runtime
    def initialize(tenant, store: Sidekiq)
      @tenant = tenant
      @store = store
      @key = JSON.generate([RackApi.settings.app_name, RackApi.settings.environment, tenant, "runtime"])
    end

    def history
      @store.redis { |redis| redis.call("LRANGE", @key, 0, 99) }.map { |item| JSON.parse(item) }
    end

    def publish(values)
      raise ArgumentError unless values.is_a?(Hash) && values.size <= 100
      values.each do |name, value|
        if name.match?(/\Aflag_\w{1,50}\z/) && value.is_a?(Hash)
          raise ArgumentError unless (value.keys - %w[percent segments starts ends]).empty?
          raise ArgumentError unless value["percent"].is_a?(Integer) && (0..100).cover?(value["percent"])

          segments = value.fetch("segments", [])
          raise ArgumentError unless segments.is_a?(Array) && segments.length <= 100 && segments.all? { |s| s.is_a?(String) && s.match?(/\A[\w-]{1,64}\z/) }

          first, last = %w[starts ends].map do |key|
            next unless value.key?(key)
            raise ArgumentError unless value[key].is_a?(String) && value[key].match?(/(?:Z|[+-]\d\d:\d\d)\z/)

            Time.iso8601(value[key])
          end
          raise ArgumentError if first && last && first >= last
          next
        end
        range = name == "cache_ttl" ? 0..86_400 : 0..100
        raise ArgumentError unless name.match?(/\A(cache_ttl|flag_\w{1,50})\z/) && value.is_a?(Integer) && range.cover?(value)
      end
      revision = JSON.generate(time: Time.now.utc.iso8601, values: values)
      @store.redis do |redis|
        redis.call("EVAL", "redis.call('LPUSH',KEYS[1],ARGV[1]);return redis.call('LTRIM',KEYS[1],0,99)", 1, @key, revision)
      end
    end

    def rollback(index)
      publish(history.fetch(index).fetch("values"))
    end

    def diff(index)
      versions = history
      previous = versions.fetch(index).fetch("values")
      current = versions.first.fetch("values")
      (previous.keys | current.keys).to_h { |key| [key, [previous[key], current[key]]] }.reject { |_, pair| pair.first == pair.last }
    end

    def current
      value = @store.redis { |redis| redis.call("LINDEX", @key, 0) }
      value ? JSON.parse(value).fetch("values") : {}
    end

    def variant(feature, subject, segments: [], now: Time.now)
      percent = current["flag_#{feature}"]
      return if percent.nil?

      if percent.is_a?(Hash)
        return "A" if percent["starts"] && now < Time.iso8601(percent["starts"])
        return "A" if percent["ends"] && now >= Time.iso8601(percent["ends"])

        targets = percent.fetch("segments", [])
        return "A" if targets.any? && (segments & targets).empty?

        percent = percent.fetch("percent")
      end
      bucket = Digest::SHA256.hexdigest(JSON.generate([@tenant, feature, subject])).hex % 100
      bucket < percent ? "B" : "A"
    end

    class Vault
      def initialize(path)
        raise ArgumentError unless path.match?(%r{\A\w[\w/-]+\z})

        @path = path
        @lock = Mutex.new
      end

      def fetch(name)
        @lock.synchronize do
          now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          if !@expires || now >= @expires
            raw, _, status = Open3.capture3("vault", "kv", "get", "-format=json", @path)
            raise IOError unless status.success?

            @data = JSON.parse(raw).fetch("data").fetch("data")
            @expires = now + 60
          end
          @data.fetch(name)
        end
      end
    end
  end
end
