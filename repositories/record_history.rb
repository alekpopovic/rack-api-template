# frozen_string_literal: true

class RecordHistory
  def initialize(db, tenant)
    @events = db[:record_events].where(tenant_id: tenant)
    @tenant = tenant
  end

  def append(row, action)
    id = row.fetch(:external_id)
    purged = action == "purged"
    @events.where(external_id: id).update(payload: nil) if purged
    @events.insert(tenant_id: @tenant, external_id: id, version: row.fetch(:lock_version),
      action: action, payload: purged ? nil : row.fetch(:payload))
  end

  def replay(id, through: nil)
    stream = @events.where(external_id: id)
    stream = stream.where(Sequel[:id] <= through) if through
    event = stream.reverse(:id).first
    return unless event && event[:payload] && event[:action] != "deleted"

    { external_id: id, payload: event[:payload], lock_version: event[:version] }
  end
end
