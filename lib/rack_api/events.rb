# frozen_string_literal: true

module RackApi
  module Events
    class << self
      def publish(db, tenant, type, data, subscriptions: RackApi.settings.subscriptions)
        publish_many(db, tenant, type, [data], subscriptions: subscriptions)
      end

      def publish_many(db, tenant, type, items, subscriptions:)
        targets = subscriptions.matches(tenant, type)
        rows = items.flat_map do |data|
          payload = Sequel.pg_jsonb(data.merge(tenant_id: tenant, type: type, schema_version: 1))
          targets.map do |destination|
            { id: SecureRandom.uuid, destination: destination, payload: payload }
          end
        end
        db[:outbox_events].multi_insert(rows) unless rows.empty?
      end
    end
  end
end
