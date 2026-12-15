# frozen_string_literal: true

module RackApi
  module Archive
    class << self
      def prune(db, months)
        return if months.zero?

        cutoff = Date.today << months
        db.tables.each do |table|
          match = /\A(audit_entries|outbox_events)_archive_(\d{8})\z/.match(table.to_s)
          next unless match && (Date.strptime(match[2], "%Y%m%d") >> 1) <= cutoff

          parent = "#{match[1]}_archive"
          if db.fetch("SELECT 1 FROM pg_inherits WHERE inhparent = ?::regclass AND inhrelid = ?::regclass", parent, table.to_s).any?
            db.drop_table(table)
          end
        end
      end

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
