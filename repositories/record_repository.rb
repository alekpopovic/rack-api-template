# frozen_string_literal: true

class RecordRepository
  TABLE = :records

  def initialize(db, tenant:, publish: false)
    raise ArgumentError, "Missing tenant" unless tenant.is_a?(String) && !tenant.empty?

    @db = db
    @tenant = tenant
    @publish = publish
    @table = db[self.class::TABLE]
    @rows = @table.where(tenant_id: tenant, deleted_at: nil)
  end

  def transaction(&block)
    @db.transaction(&block)
  end

  def list(limit:, cursor: nil, sort: "asc", q: nil, external_id: nil)
    rows = @rows
    rows = rows.where(external_id: external_id) if external_id
    if q
      pattern = "%#{rows.escape_like(q)}%"
      rows = rows.where(Sequel.ilike(:external_id, pattern) | Sequel.ilike(Sequel.cast(:payload, String), pattern))
    end
    descending = sort == "desc"
    rows = rows.where(descending ? Sequel[:id] < cursor : Sequel[:id] > cursor) if cursor
    rows.order(descending ? Sequel.desc(:id) : :id).limit(limit + 1).all
  end

  def find(id)
    @rows.first(external_id: id)
  end

  def create(id, payload, upsert: false)
    transaction do
      values = { payload: Sequel.pg_jsonb_wrap(payload) }
      changes = upsert ? values.merge(next_version, deleted_at: nil) : nil
      row = @table.insert_conflict(target: [:tenant_id, :external_id], update: changes).returning
        .insert(values.merge(tenant_id: @tenant, external_id: id)).first
      fail_request(409, "RECORD_EXISTS") unless row
      publish(row, "created")
    end
  end

  def change(id, version, action)
    transaction do
      scope = @rows.where(external_id: id)
      current = scope.for_update.first
      fail_request(404, "NOT_FOUND_ERROR") unless current
      fail_request(412, "VERSION_CONFLICT") unless current[:lock_version] == version

      row = scope.returning.update(next_version.merge(yield(current))).first
      publish(row, action)
    end
  end

  private

  def next_version
    { lock_version: Sequel[self.class::TABLE][:lock_version] + 1, updated_at: Sequel::CURRENT_TIMESTAMP }
  end

  def publish(row, action)
    if @publish
      event = { resource: self.class::TABLE, action: action, tenant_id: @tenant,
        external_id: row[:external_id], version: row[:lock_version] }
      @db[:outbox_events].insert(id: SecureRandom.uuid, payload: Sequel.pg_jsonb(event))
    end
    row
  end

  def fail_request(status, code)
    raise RackApi::Errors::RequestError.new(code.tr("_", " ").capitalize, status: status, code: code)
  end
end
