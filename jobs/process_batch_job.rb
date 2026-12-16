# frozen_string_literal: true

class ProcessBatchJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    return unless RackApi.settings.jobs_enabled

    db = RackApi::Database.pool
    schedule(db)
    if defined?(RackApi::WorkflowRun) && db.table_exists?(:workflow_runs)
      db[:workflow_runs].where(paused: false, finished: false).order(:updated_at).limit(20).select(:tenant, :id).all.each do |run|
        RackApi::WorkflowRun.new(db, run[:tenant]).advance(run[:id])
      rescue RackApi::Errors::RequestError => error
        raise unless error.status == 429
      end
    end
    parents = db[:batch_jobs].where(state: BatchRepository::ACTIVE).select(:id)
    blocked = db[:job_edges].where(parent: parents).select(:child)
    ready = db[:batch_jobs].where(state: BatchRepository::ACTIVE, paused: false).exclude(id: blocked)
      .where(Sequel.|({ run_at: nil }, Sequel[:run_at] <= Time.now))
      .where(Sequel.|({ depends_on: nil }, Sequel.~(depends_on: parents)))
    weights = RackApi.settings.priorities
    score = weights.empty? ? Sequel[:priority] : Sequel[:priority] + Sequel.case(weights, 0, :tenant_id)
    overdue = Sequel.case([[Sequel[:updated_at] < Time.now - 300, 1]], 0)
    ready.order(Sequel.desc(overdue), Sequel.desc(score), :updated_at).limit(20).select(:id, :tenant_id).each do |row|
      repository = BatchRepository.new(db, tenant: row[:tenant_id])
      10.times { break unless repository.step(row[:id]) }
    end
  end

  private

  def schedule(db)
    require "fugit"
    db[:batch_schedules].where { due <= Time.now }.limit(25).all.each do |entry|
      db.transaction do
        scope = db[:batch_schedules].where(entry)
        next unless scope.for_update.skip_locked.first

        scope.update(due: Fugit::Cron.parse(entry[:cron]).next_time.to_t)
        db.transaction(savepoint: true) do
          BatchRepository.new(db, tenant: entry[:tenant_id]).enqueue([entry[:item]])
        end
      rescue RackApi::Errors::RequestError => error
        raise unless error.status == 429
      end
    end
  end
end
