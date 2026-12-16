# frozen_string_literal: true

class RecordRepository
  TABLE = :records
  RELATIONS = {}.freeze

  def initialize(db, tenant:, publish: false, settings: RackApi.settings)
    raise ArgumentError, "Missing tenant" unless tenant.is_a?(String) && !tenant.empty?

    @db = db
    @tenant = tenant
    @publish = publish
    @settings = settings
    @cipher = settings.field_cipher if self.class::TABLE == :records
    @table = db[self.class::TABLE]
    @rows = @table.where(tenant_id: tenant, deleted_at: nil)
  end

  def transaction(&block)
    @db.transaction(&block)
  end

  attr_reader :facets

  def list(limit:, cursor: nil, sort: "asc", q: nil, external_id: nil, gt: nil, lt: nil, search: nil, **filters)
    rows = @rows
    rows = rows.where(external_id: external_id) if external_id
    rows = rows.where(Sequel[:id] > gt) if gt
    rows = rows.where(Sequel[:id] < lt) if lt
    rows = rows.where(external_id: filters[:in].split(",")) if filters[:in]
    if search
      rows = rows.where(Sequel.lit("to_tsvector('simple', external_id || ' ' || payload::text) @@ plainto_tsquery('simple', ?)", search))
    end
    if q
      pattern = "%#{rows.escape_like(q)}%"
      rows = rows.where(Sequel.ilike(:external_id, pattern) | Sequel.ilike(Sequel.cast(:payload, :text), pattern))
    end
    [:category, :status].each do |key|
      rows = rows.where(Sequel.lit("payload ->> ? = ?", key.to_s, filters[key])) if filters[key]
    end
    @facets = nil
    if (field = filters[:facet])
      value = Sequel.lit("left(payload ->> ?, 64)", field)
      @facets = rows.where(Sequel.lit("jsonb_typeof(payload -> ?) = 'string'", field))
        .select(value.as(:value), Sequel.function(:count, :id).as(:count)).group(:value)
        .order(Sequel.desc(:count), :value).limit(25).all
    end
    descending = sort == "desc"
    rows = rows.where(descending ? Sequel[:id] < cursor : Sequel[:id] > cursor) if cursor
    rows.order(descending ? Sequel.desc(:id) : :id).limit(limit + 1).all.map { |row| decode(row) }
  end

  def related(rows, field)
    target = self.class::RELATIONS[field]
    raise RackApi::Errors::ValidationError, { include: ["unknown relationship"] } unless target

    ids = rows.map { |row| row[:payload][field] }
    related = @db[target].where(tenant_id: @tenant, deleted_at: nil, external_id: ids).to_hash(:external_id)
    target == :records ? related.transform_values { |row| @settings.field_cipher.decode(row, @tenant) } : related
  end

  def find(id)
    scope = @rows.where(external_id: id)
    return decode(scope.first) if @settings.cache_ttl.zero?

    # A lightweight version query makes invalidation transactional, even across processes.
    version = scope.get([:id, :lock_version])
    return unless version

    cache = RackApi::Cache.new(@tenant, [self.class::TABLE, id], version: version)
    row = cache.fetch(ttl: @settings.cache_ttl) { scope.first }
    decode(row&.transform_keys(&:to_sym))
  end

  def create(id, payload, upsert: false)
    transaction do
      values = { payload: Sequel.pg_jsonb_wrap(encode(id, payload)) }
      changes = upsert ? values.merge(next_version, deleted_at: nil) : nil
      row = @table.insert_conflict(target: [:tenant_id, :external_id], update: changes).returning
        .insert(values.merge(tenant_id: @tenant, external_id: id)).first
      fail_request(409, "RECORD_EXISTS") unless row
      publish(row, "created")
    end
  end

  def bulk(items, update:)
    items = items.map { |item| item.merge("payload" => encode(item["external_id"], item["payload"])) }
    ids = items.map { |item| item.fetch("external_id") }
    if ids.uniq.size != ids.size
      update ? fail_request(412, "VERSION_CONFLICT") : fail_request(409, "RECORD_EXISTS")
    end
    transaction do
      rows = if update
        current = @rows.where(external_id: ids).order(:external_id).for_update.all
        fail_request(404, "NOT_FOUND_ERROR") unless current.size == items.size
        versions = current.to_h { |row| [row[:external_id], row[:lock_version]] }
        unless items.all? { |item| versions[item["external_id"]] == item["lock_version"] }
          fail_request(412, "VERSION_CONFLICT")
        end
        @rows.where(external_id: ids).returning.update(next_version.merge(payload: Sequel.case(
          items.to_h { |item| [item["external_id"], Sequel.pg_jsonb(item["payload"])] }, :payload, :external_id)))
      else
        values = items.sort_by { |item| item["external_id"] }.map do |item|
          { external_id: item["external_id"], payload: Sequel.pg_jsonb(item["payload"]), tenant_id: @tenant }
        end
        @table.returning.multi_insert(values)
      end
      ordered = rows.to_h { |row| [row[:external_id], row] }.values_at(*ids)
      publish_many(ordered, update ? "updated" : "created")
      ordered.map { |row| decode(row) }
    end
  rescue Sequel::UniqueConstraintViolation
    fail_request(409, "RECORD_EXISTS")
  end

  def recover(id, version, purge:)
    transaction do
      scope = @table.where(tenant_id: @tenant, external_id: id).exclude(deleted_at: nil)
      row = scope.for_update.first
      fail_request(404, "NOT_FOUND_ERROR") unless row
      fail_request(412, "VERSION_CONFLICT") unless row[:lock_version] == version

      if purge
        scope.delete
        publish(row, "purged")
      else
        publish(scope.returning.update(next_version.merge(deleted_at: nil)).first, "restored")
      end
    end
  end

  def change(id, version, action)
    transaction do
      scope = @rows.where(external_id: id)
      current = scope.for_update.first
      fail_request(404, "NOT_FOUND_ERROR") unless current
      fail_request(412, "VERSION_CONFLICT") unless current[:lock_version] == version

      changes = yield(decode(current))
      changes[:payload] = Sequel.pg_jsonb(encode(id, changes[:payload])) if changes.key?(:payload)
      row = scope.returning.update(next_version.merge(changes)).first
      publish(row, action)
    end
  end

  private

  def decode(row)
    @cipher ? @cipher.decode(row, @tenant) : row
  end

  def encode(id, data)
    @cipher ? @cipher.encode(data, @tenant, id) : data
  end

  def next_version
    { lock_version: Sequel[self.class::TABLE][:lock_version] + 1, updated_at: Sequel::CURRENT_TIMESTAMP }
  end

  def publish(row, action)
    publish_many([row], action)
    decode(row)
  end

  def publish_many(rows, action)
    if self.class::TABLE == :records && @settings.record_events
      history = RecordHistory.new(@db, @tenant)
      rows.each { |row| history.append(row, action) }
    end
    @settings.plan(@tenant)&.verify(@db) unless action == "purged"
    return unless @publish

    type = "#{self.class::TABLE.to_s.singularize}.#{action}"
    data = rows.map do |row|
      { resource: self.class::TABLE, action: action, external_id: row[:external_id], version: row[:lock_version] }
    end
    RackApi::Events.publish_many(@db, @tenant, type, data, subscriptions: @settings.subscriptions)
  end

  def fail_request(status, code)
    raise RackApi::Errors::RequestError.new(code.tr("_", " ").capitalize, status: status, code: code)
  end
end
