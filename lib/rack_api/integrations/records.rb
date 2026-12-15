# frozen_string_literal: true

module RackApi
  module Integrations
    class Records < RecordRepository
      class << self
        def connect
          Database.connect
        end

        def migrate(db)
          Database.migrate(db)
        end
      end

      def put(id, data)
        create(id, data, upsert: true).fetch(:id)
      end

      def fetch(id)
        row = find(id)
        JSON.parse(JSON.generate(row[:payload])) if row
      end
    end
  end
end
