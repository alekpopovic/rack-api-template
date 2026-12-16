# frozen_string_literal: true

class ReindexJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform(tenant, event_id)
    settings = RackApi.settings
    raise ArgumentError if settings.dedicated_tenant && tenant != settings.dedicated_tenant

    once([tenant, event_id].to_json, lease: 600) do
      RackApi::Database.resource(settings, tenant, read: false) do |db|
        rows = db[:records].where(tenant_id: tenant, deleted_at: nil).select(:id, :external_id)
        RackApi::Search.new(tenant).rebuild(rows.enum_for(:paged_each))
      end
    end
  end
end
