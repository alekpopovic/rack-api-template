# frozen_string_literal: true

require "sidekiq/api"

module RackApi
  class Metrics
    BUCKETS = [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10].freeze

    def initialize(settings)
      @token = settings.metrics_token
      @key = "#{settings.app_name}:http_metrics"
    end

    def observe(status, seconds)
      return if @token.empty?

      Sidekiq.redis do |redis|
        redis.pipelined do |pipe|
          pipe.call("HINCRBY", @key, "status_#{status / 100}xx", 1)
          pipe.call("HINCRBYFLOAT", @key, "sum", seconds)
          pipe.call("HINCRBY", @key, "count", 1)
          BUCKETS.each { |bound| pipe.call("HINCRBY", @key, bound.to_s, 1) if seconds <= bound }
        end
      end
    rescue RedisClient::Error, ConnectionPool::TimeoutError
      RackApi.logger.warn(event: "metrics_write_failed")
    end

    def call(env)
      return [404, {}, []] unless env["PATH_INFO"].empty? || env["PATH_INFO"] == "/"
      return [401, {}, []] unless Rack::Utils.secure_compare(env["HTTP_AUTHORIZATION"].to_s, "Bearer #{@token}")

      [200, { "content-type" => "text/plain; version=0.0.4", "cache-control" => "no-store" }, [collect.join("\n") + "\n"]]
    end

    private

    def collect
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      data = Sidekiq.redis { |redis| redis.call("HGETALL", @key) }.to_h
      lines = ["rack_redis_seconds #{Process.clock_gettime(Process::CLOCK_MONOTONIC) - start}"]
      2.upto(5) { |n| lines << %(rack_http_requests_total{status="#{n}xx"} #{data["status_#{n}xx"].to_i}) }
      lines << "# TYPE rack_http_duration_seconds histogram"
      BUCKETS.each { |n| lines << %(rack_http_duration_seconds_bucket{le="#{n}"} #{data[n.to_s].to_i}) }
      lines << %(rack_http_duration_seconds_bucket{le="+Inf"} #{data["count"].to_i})
      lines << "rack_http_duration_seconds_count #{data["count"].to_i}"
      lines << "rack_http_duration_seconds_sum #{data["sum"].to_f}"
      lines << "rack_gc_collections_total #{GC.stat(:count)}"
      lines << "rack_heap_live_slots #{GC.stat(:heap_live_slots)}"
      lines << "rack_memory_bytes #{File.read("/proc/self/status")[/^VmRSS:\s+(\d+)/, 1].to_i * 1024}" if File.file?("/proc/self/status")
      stats = Sidekiq::Stats.new
      lines << "sidekiq_failed_total #{stats.failed}"
      lines << "sidekiq_dead #{stats.dead_size}"
      %w[critical default low].each do |name|
        lines << %(sidekiq_latency_seconds{queue="#{name}"} #{Sidekiq::Queue.new(name).latency})
      end
      if defined?(Puma) && Puma.respond_to?(:stats_hash) && Puma.instance_variable_get(:@get_stats)
        info = Puma.stats_hash
        workers = info.fetch(:worker_status, []).map { |worker| worker[:last_status] || {} }
        lines << "puma_busy_threads #{workers.empty? ? info[:busy_threads].to_i : workers.sum { |w| w[:busy_threads].to_i }}"
      end
      lines
    end
  end
end
