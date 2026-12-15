# frozen_string_literal: true

class CleanupJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    days = RackApi.settings.retention_days
    return if days.zero?

    cutoff = Time.now - days * 86_400
    db = RackApi::Database.pool
    db[:outbox_events].where(state: "delivered").where { finished_at < cutoff }.delete
    RackApi::ResourceTables::ALL.each do |table|
      db[table].where { deleted_at < cutoff }.delete
    end
  end
end
