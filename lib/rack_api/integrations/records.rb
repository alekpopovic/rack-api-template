# frozen_string_literal: true

module RackApi
  module Integrations
    class Records
      class << self
        def connect
          require "sequel"
          Sequel.connect(ENV.fetch("DATABASE_URL"), max_connections: RackApi.settings.max_threads, connect_timeout: 3)
        end

        def migrate(db)
          require "sequel/extensions/migration"
          Sequel::Migrator.run(db, File.join(ROOT, "db/migrations"))
        end
      end

      def initialize(db, tenant:)
        raise ArgumentError, "Missing tenant" if tenant.to_s.empty?

        @tenant = tenant
        @records = db[:records].where(tenant_id: tenant)
      end

      def put(id, data)
        payload = JSON.generate(data)
        @records.insert_conflict(target: [:tenant_id, :external_id], update: { payload: payload })
          .insert(tenant_id: @tenant, external_id: id, payload: payload)
      end

      def fetch(id)
        payload = @records.where(external_id: id).get(:payload)
        JSON.parse(payload) if payload
      end
    end
  end
end
