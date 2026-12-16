# frozen_string_literal: true

class MaintainOperationsJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    settings = RackApi.settings
    return unless settings.database_enabled?

    db = RackApi::Database.pool
    RackApi::JobLock.try(db, "maintenance") { maintain(db, settings) }
  end

  private

  def maintain(db, settings)
    RackApi::Diagnostics.new(db).snapshot
    RackApi::Archive.prune(db, settings.archive_months)
    now = Time.now
    db[:operator_activity].where(Sequel[:seen] < now - settings.admin_idle).delete
    receipts = db[:request_receipts].where { expires_at < now }
    receipts.where(digest: receipts.select(:digest).limit(1000)).delete
    if settings.audit_days.positive?
      cutoff = now - settings.audit_days * 86_400
      entries = db[:audit_entries].where { created_at < cutoff }
      RackApi::Archive.move(db, :audit_entries, entries)
    end
    db[:managed_keys].where(revoked_at: nil).where { expires_at <= now }.update(revoked_at: now)
    return unless settings.jobs_enabled

    cutoff = now - 600
    stale = db[:batch_jobs].where(state: "running", paused: false).where { updated_at < cutoff }
    if stale.any?
      RackApi.logger.warn(event: "batch_stalled", count: stale.count)
      ProcessBatchJob.perform_async
    end
  end
end
