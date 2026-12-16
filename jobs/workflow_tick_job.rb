# frozen_string_literal: true

class WorkflowTickJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform(tenant, id, revision)
    return unless RackApi.settings.jobs_enabled && defined?(RackApi::WorkflowRun)
    return unless [nil, tenant].include?(RackApi.settings.dedicated_tenant)

    db = RackApi::Database.pool
    db.transaction do
      run = db[:workflow_runs].where(tenant: tenant, id: id, paused: false, finished: false)
      row = run.for_update.skip_locked.first
      next unless row && row[:updated_at].iso8601(6) == revision

      RackApi::WorkflowRun.new(db, tenant).advance(id)
    end
  rescue RackApi::Errors::RequestError => error
    raise unless error.status == 429
  end
end
