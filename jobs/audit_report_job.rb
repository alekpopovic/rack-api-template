# frozen_string_literal: true

class AuditReportJob < ApplicationJob
  class << self
    def validate(tenant, group, days, settings)
      raise ArgumentError unless tenant.is_a?(String) && tenant.match?(/\A[\w-]{1,64}\z/) && [nil, tenant].include?(settings.dedicated_tenant)
      raise ArgumentError unless %w[operation status].include?(group) && %w[1 7 30].include?(days)
    end

    def rows(db, tenant, group, days, settings)
      validate(tenant, group, days, settings)
      cutoff = Time.now - days.to_i * 86_400
      db[:audit_entries].where(tenant_id: tenant).where { created_at >= cutoff }
        .group_and_count(group.to_sym).order(Sequel.desc(:count)).limit(100).all
    end
  end

  def perform(key, tenant, group, days)
    rows = RackApi::Database.with_connection { |db| self.class.rows(db, tenant, group, days, RackApi.settings) }
    raise IOError unless RackApi::Cache.redis("SET", key, JSON.generate(rows), "EX", 86_400)
  end
end
