# frozen_string_literal: true

module RackApi
  module Archive
    class << self
      def move(db, source, scope)
        raise ArgumentError unless [:audit_entries, :outbox_events].include?(source)

        table = "#{source}_archive"
        db.transaction do
          rows = scope.order(:created_at).limit(500).for_update.skip_locked.all
          next 0 if rows.empty?

          rows.map { |row| row[:created_at].utc.strftime("%Y-%m-01") }.uniq.each do |month|
            finish = (Date.iso8601(month) >> 1).iso8601
            partition = "#{table}_#{month.delete("-")}"
            next if db.table_exists?(partition.to_sym)

            db.get(Sequel.function(:pg_advisory_xact_lock, Sequel.function(:hashtext, table)))
            db.run("CREATE TABLE IF NOT EXISTS #{partition} PARTITION OF #{table} FOR VALUES FROM ('#{month} UTC') TO ('#{finish} UTC')")
          end
          db[table.to_sym].multi_insert(rows)
          scope.where(id: rows.map { |row| row[:id] }).delete
        end
      end
    end
  end
end
