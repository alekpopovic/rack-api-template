# frozen_string_literal: true

class RecordProjection
  def initialize(db, tenant)
    raise ArgumentError if tenant.to_s.empty?

    @current = db[:record_events].where(tenant_id: tenant)
      .select(:external_id, :action, :version, :created_at)
      .distinct(:external_id).order(:external_id, Sequel.desc(:id)).from_self
  end

  def summary
    @current.select_group(:action).select_append { count(:external_id).as(:total) }.order(:action).all
  end

  def recent
    @current.exclude(action: ["deleted", "purged"]).reverse(:created_at, :external_id).limit(100).all
  end
end
