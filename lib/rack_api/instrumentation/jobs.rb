# frozen_string_literal: true

module RackApi
  module Instrumentation
    module Jobs
      class Client
        include Sidekiq::ClientMiddleware

        def call(_class, job, _queue, _pool)
          job["request_id"] ||= Sidekiq::Context.current[:request_id]
          Telemetry.inject(job)
          yield
        end
      end

      class Server
        include Sidekiq::ServerMiddleware

        def call(_worker, job, queue)
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          Sidekiq::Context.with(request_id: job["request_id"]) do
            Telemetry.trace("job #{job["class"]}", job) { yield }
          end
        ensure
          elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
          RackApi.logger.info(event: "job_finished", queue: queue, request_id: job["request_id"],
            duration_ms: (elapsed * 1000).round(2), failed: !!$!)
        end
      end
    end
  end
end
