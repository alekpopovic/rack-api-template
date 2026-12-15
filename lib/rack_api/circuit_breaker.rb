# frozen_string_literal: true

module RackApi
  class CircuitBreaker
    class Open < RuntimeError; end

    def initialize(clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @clock = clock
      @lock = Mutex.new
      @failures = 0
    end

    def call
      @lock.synchronize do
        raise Open, "Service temporarily unavailable" if @until && @clock.call < @until

        @until = @clock.call + 30 if @until
      end
      begin
        result = yield
      rescue ArgumentError
        reset
        raise
      rescue StandardError
        @lock.synchronize do
          @failures += 1
          @until = @clock.call + 30 if @failures >= 5
        end
        raise
      end
      reset
      result
    end

    private

    def reset
      @lock.synchronize do
        @failures = 0
        @until = nil
      end
    end
  end
end
