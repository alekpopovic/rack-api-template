# frozen_string_literal: true

module RackApi
  module Events
    class << self
      def publish(db, tenant, type, data, subscriptions: RackApi.settings.subscriptions)
        publish_many(db, tenant, type, [data], subscriptions: subscriptions)
      end

      def publish_many(db, tenant, type, items, subscriptions:)
        targets = subscriptions.matches(tenant, type).select { |target| subscriptions.subscribed?(db, target, tenant, type) }
        rows = items.flat_map do |data|
          event_id = SecureRandom.uuid
          targets.map do |destination|
            version = subscriptions.version(destination)
            payload = data.merge(tenant_id: tenant, type: type, schema_version: version)
            payload.merge!(event_id: event_id, occurred_at: Time.now.utc.iso8601(6)) if version == 2
            { id: SecureRandom.uuid, destination: destination, payload: Sequel.pg_jsonb(payload) }
          end
        end
        db[:outbox_events].multi_insert(rows) unless rows.empty?
      end
    end
  end
end
