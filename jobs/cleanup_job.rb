# frozen_string_literal: true

class CleanupJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    days = RackApi.settings.retention_days
    return if days.zero?

    cutoff = Time.now - days * 86_400
    db = RackApi::Database.pool
    RackApi::Archive.move(db, :outbox_events, db[:outbox_events].where(state: "delivered").where { finished_at < cutoff })
    parents = db[:batch_jobs].exclude(depends_on: nil).select(:depends_on)
    purge(db[:batch_jobs].where(state: ["completed", "cancelled"]).exclude(id: parents).exclude(id: db[:job_edges].select(:parent)).where { updated_at < cutoff })
    RackApi::ResourceTables::ALL.each do |table|
      purge(db[table].where { deleted_at < cutoff })
    end
  end

  private

  def purge(rows)
    loop do
      deleted = rows.where(id: rows.select(:id).order(:id).limit(500)).delete
      break if deleted < 500
    end
  end
end
