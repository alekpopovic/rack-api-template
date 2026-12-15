# frozen_string_literal: true

module RackApi
  module SqlTracing
    SLOW = Concurrent::AtomicFixnum.new

    def log_connection_yield(sql, connection, args = nil, &block)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      selects = Thread.current[:rack_selects]
      if selects && sql.start_with?("SELECT")
        shape = sql.partition(" WHERE ").first
        selects[shape.hash] += 1
      end
      Telemetry.span("postgres.query") { super(sql, connection, args, &block) }
    ensure
      elapsed = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000
      if elapsed >= RackApi.settings.slow_ms
        SLOW.increment
        RackApi.logger.warn(event: "slow_sql", duration_ms: elapsed.round(1), request_id: Sidekiq::Context.current[:request_id])
      end
    end
  end
end
