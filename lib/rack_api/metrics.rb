# frozen_string_literal: true

require "sidekiq/api"

module RackApi
  class Metrics
    BUCKETS = [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10].freeze

    def initialize(settings)
      @active = Concurrent::AtomicFixnum.new
      @database = settings.database_enabled?
      @monitoring = settings.monitoring
      @token = settings.metrics_token
      @key = "#{settings.app_name}:http_metrics"
    end

    def track
      @active.increment
      yield
    ensure
      @active.decrement
    end

    def observe(status, seconds, route, queries)
      return if @token.empty?

      Sidekiq.redis do |redis|
        redis.pipelined do |pipe|
          pipe.call("HINCRBY", @key, "status_#{status / 100}xx", 1)
          pipe.call("HINCRBYFLOAT", @key, "sum", seconds)
          pipe.call("HINCRBY", @key, "count", 1)
          pipe.call("HINCRBY", @key, "#{route}:count", 1)
          pipe.call("HINCRBY", @key, "#{route}:queries", queries)
          pipe.call("HINCRBYFLOAT", @key, "#{route}:sum", seconds)
          BUCKETS.each do |bound|
            next if seconds > bound

            pipe.call("HINCRBY", @key, bound.to_s, 1)
            pipe.call("HINCRBY", @key, "#{route}:#{bound}", 1)
          end
        end
      end
    rescue RedisClient::Error, ConnectionPool::TimeoutError
      RackApi.logger.warn(event: "metrics_write_failed")
    end

    def client(tenant)
      return if @token.empty?

      Sidekiq.redis { |redis| redis.call("HINCRBY", @key, "client_#{tenant}", 1) }
    rescue RedisClient::Error, ConnectionPool::TimeoutError
      nil
    end

    def call(env)
      return [404, {}, []] unless env["PATH_INFO"].empty? || env["PATH_INFO"] == "/"
      return [401, {}, []] unless Rack::Utils.secure_compare(env["HTTP_AUTHORIZATION"].to_s, "Bearer #{@token}")

      [200, { "content-type" => "text/plain; version=0.0.4", "cache-control" => "no-store" }, [collect.join("\n") + "\n"]]
    end

    private

    def database_metrics
      Database.with_connection do |db|
        events = db[:outbox_events]
        oldest = events.where(state: "pending").min(:created_at)
        ["rack_db_connections #{db.pool.size}", "rack_db_pool_limit #{db.pool.max_size}",
          "rack_batches_active #{db[:batch_jobs].where(state: BatchRepository::ACTIVE).count}",
          "rack_outbox_pending #{events.where(state: "pending").count}",
          "rack_outbox_failed #{events.where(state: "failed").count}",
          "rack_outbox_oldest_seconds #{oldest ? (Time.now - oldest).to_i : 0}"]
      end
    rescue Errors::RequestError
      []
    end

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
      lines << "rack_active_requests #{@active.value - 1}"
      lines << "# TYPE rack_route_duration_seconds histogram"
      data.each_key do |field|
        if field.match?(/\Aclient_[\w-]{1,64}\z/)
          lines << %(rack_client_requests_total{tenant="#{field.delete_prefix("client_")}"} #{data[field].to_i})
        end
        next unless field.end_with?(":count")

        route = field.delete_suffix(":count")
        (BUCKETS + ["+Inf"]).each do |bound|
          value = data["#{route}:#{bound == "+Inf" ? "count" : bound}"].to_i
          lines << %(rack_route_duration_seconds_bucket{route="#{route}",le="#{bound}"} #{value})
        end
        lines << %(rack_route_duration_seconds_count{route="#{route}"} #{data[field]})
        lines << %(rack_route_duration_seconds_sum{route="#{route}"} #{data["#{route}:sum"].to_f})
        lines << %(rack_sql_queries_total{route="#{route}"} #{data["#{route}:queries"].to_i})
      end
      Cache::COUNTS.each { |key, count| lines << %(rack_cache_total{result="#{key}"} #{count.value}) }
      lines.concat(database_metrics) if @database
      if RackApi.settings.replica
        begin
          lag = Database.lag(Database.replica(RackApi.settings.replica))
          lines << "rack_replica_replay_bytes #{lag || -1}"
        rescue StandardError
          lines << "rack_replica_replay_bytes -1"
        end
      end
      if @monitoring
        lines << "rack_gc_seconds_total #{GC.stat(:time).fdiv(1000)}"
        lines << "rack_yjit_enabled #{RubyVM::YJIT.enabled? ? 1 : 0}"
        lines << "rack_yjit_code_bytes #{RubyVM::YJIT.runtime_stats&.fetch(:inline_code_size, 0).to_i}"
        Sidekiq::ProcessSet.new(false).each do |worker|
          identity = Digest::SHA256.hexdigest(worker["identity"].to_s)[0, 12]
          lines << %(rack_worker_memory_bytes{worker="#{identity}"} #{worker["rss"].to_i * 1024})
        end
      end
      lines << "rack_gc_collections_total #{GC.stat(:count)}"
      lines << "rack_heap_live_slots #{GC.stat(:heap_live_slots)}"
      lines << "rack_memory_bytes #{File.read("/proc/self/status")[/^VmRSS:\s+(\d+)/, 1].to_i * 1024}" if File.file?("/proc/self/status")
      lines << "rack_slow_sql_total #{SqlTracing::SLOW.value}"
      stats = Sidekiq::Stats.new
      lines << "sidekiq_failed_total #{stats.failed}"
      lines << "sidekiq_dead #{stats.dead_size}"
      %w[critical default low].each do |name|
        lines << %(rack_queue_depth{queue="#{name}"} #{Sidekiq::Queue.new(name).size})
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
