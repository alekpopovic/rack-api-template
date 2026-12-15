# frozen_string_literal: true

class ProcessBatchJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    return unless RackApi.settings.jobs_enabled

    db = RackApi::Database.pool
    db[:batch_jobs].where(state: BatchRepository::ACTIVE).order(:updated_at).limit(20).select(:id, :tenant_id).all.each do |row|
      repository = BatchRepository.new(db, tenant: row[:tenant_id])
      10.times { break unless repository.step(row[:id]) }
    end
  end
end
