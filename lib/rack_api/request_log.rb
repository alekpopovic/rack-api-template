# frozen_string_literal: true

module RackApi
  class RequestLog
    LOCK = Mutex.new
    @entries = []
    class << self
      def record(env, status, elapsed)
        return unless env["PATH_INFO"].start_with?("/api/")

        entry = { at: Time.now.utc.iso8601, request_id: env["action_dispatch.request_id"],
          method: env["REQUEST_METHOD"], status: status, duration_ms: (elapsed * 1000).round(1) }
        LOCK.synchronize do
          @entries.shift if @entries.length >= 200
          @entries << entry
        end
      end

      def recent
        LOCK.synchronize { @entries.reverse }
      end
    end
  end
end
