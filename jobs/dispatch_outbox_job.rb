# frozen_string_literal: true

class DispatchOutboxJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    return unless RackApi.settings.outbox_enabled

    db = RackApi::Database.pool
    limit = [RackApi.settings.dispatch_threads, RackApi.settings.worker_pool].min
    depth = db[:outbox_events].where(state: "pending").where { available_at <= Time.now }.limit(limit * 25).count
    workers = [(depth / 25.0).ceil, limit].min
    threads = Array.new(workers) do
      Thread.new do
        outbox = Outbox.new(db)
        25.times { break unless outbox.dispatch }
      end
    end
    threads.each(&:join)
  end
end
