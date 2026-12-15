# frozen_string_literal: true

class ProcessBatchJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    return unless RackApi.settings.jobs_enabled

    db = RackApi::Database.pool
    parents = db[:batch_jobs].where(state: BatchRepository::ACTIVE).select(:id)
    ready = db[:batch_jobs].where(state: BatchRepository::ACTIVE)
      .where(Sequel.|({ run_at: nil }, Sequel[:run_at] <= Time.now))
      .where(Sequel.|({ depends_on: nil }, Sequel.~(depends_on: parents)))
    ready.order(Sequel.desc(:priority), :updated_at).limit(20).select(:id, :tenant_id).each do |row|
      repository = BatchRepository.new(db, tenant: row[:tenant_id])
      10.times { break unless repository.step(row[:id]) }
    end
  end
end
