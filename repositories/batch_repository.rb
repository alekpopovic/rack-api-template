# frozen_string_literal: true

class BatchRepository
  ACTIVE = ["queued", "running"].freeze
  CHUNK = 100

  def initialize(db, tenant:)
    @db = db
    @tenant = tenant
    @jobs = db[:batch_jobs].where(tenant_id: tenant)
  end

  def enqueue(items, run_at: nil, depends_on: nil, priority: 0)
    time = Time.iso8601(run_at) if run_at
    identity = time || depends_on || priority.positive? ? [items, time&.utc&.iso8601(6), depends_on, priority] : items
    fingerprint = Digest::SHA256.hexdigest(JSON.generate(identity))
    id = SecureRandom.uuid
    @db.transaction do
      conflict if depends_on && !@jobs.where(id: depends_on).for_update.first
      inserted = @db[:batch_jobs].insert_conflict.returning.insert(id: id, tenant_id: @tenant,
        run_at: time, priority: priority, depends_on: depends_on, fingerprint: fingerprint, items: Sequel.pg_jsonb(items)).first
      if inserted
        record(id, "queued")
      else
        id = @jobs.where(fingerprint: fingerprint, state: ACTIVE).get(:id)
        conflict unless id
      end
      show(id)
    end
  end

  def show(id, schedule: false)
    row = @jobs.first(id: id)
    raise RackApi::Errors::RequestError.new("Job not found", status: 404, code: "NOT_FOUND_ERROR") unless row

    history = @db[:job_transitions].where(job_id: id).order(:id).select(:state, :created_at).all
    fields = schedule ? [:priority, :run_at, :depends_on] : []
    row.slice(:id, *fields, :state, :processed, :matched, :attempts, :created_at, :updated_at)
      .merge(total: row[:items].size, progress: row[:processed] * 100 / row[:items].size, history: history)
  end

  def transition(id, action)
    @db.transaction do
      row = @jobs.where(id: id).for_update.first
      show(id) unless row
      if action == :cancel
        conflict unless ACTIVE.include?(row[:state])
        move(id, "cancelled")
      else
        conflict unless row[:state] == "failed"
        move(id, "queued")
      end
      show(id)
    end
  rescue Sequel::UniqueConstraintViolation
    conflict
  end

  # A transaction owns one chunk. A crashed worker releases its row lock and
  # the next poll resumes from the last committed offset.
  def step(id)
    @db.transaction do
      row = @jobs.where(id: id, state: ACTIVE).for_update.skip_locked.first
      next false unless row

      next false if row[:run_at] && row[:run_at] > Time.now
      if row[:depends_on]
        parent = @jobs.where(id: row[:depends_on]).get(:state)
        if !parent || ["cancelled", "failed"].include?(parent)
          move(id, "failed")
          next false
        end
        next false unless parent == "completed"
      end
      next false unless slot?

      items = row[:items].slice(row[:processed], CHUNK)
      begin
        count = @db.transaction(savepoint: true) do
          @db[:records].where(tenant_id: @tenant, deleted_at: nil, external_id: items).count
        end
      rescue Sequel::DatabaseError
        move(id, "failed", attempts: row[:attempts] + 1)
        next false
      end
      record(id, "running") if row[:state] == "queued"
      processed = row[:processed] + items.size
      state = processed == row[:items].size ? "completed" : "running"
      @jobs.where(id: id).update(processed: processed, matched: row[:matched] + count,
        attempts: row[:attempts] + (row[:state] == "queued" ? 1 : 0), state: state, updated_at: Time.now)
      record(id, state) if state == "completed"
      state == "running"
    end
  end

  private

  def slot?
    RackApi.settings.batch_limit.times.any? do |slot|
      @db.get(Sequel.function(:pg_try_advisory_xact_lock, Sequel.function(:hashtext, "batch:#{@tenant}"), slot))
    end
  end

  def conflict
    raise RackApi::Errors::RequestError.new("Job state conflict", status: 409, code: "JOB_CONFLICT")
  end

  def move(id, state, **values)
    @jobs.where(id: id).update(values.merge(state: state, updated_at: Time.now))
    record(id, state)
  end

  def record(id, state)
    @db[:job_transitions].insert(job_id: id, state: state)
    if RackApi.settings.outbox_enabled && ["completed", "failed"].include?(state)
      RackApi::Events.publish(@db, @tenant, "job.#{state}", { job_id: id })
    end
  end
end
