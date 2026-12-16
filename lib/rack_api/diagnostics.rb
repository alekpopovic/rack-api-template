# frozen_string_literal: true

module RackApi
  class Diagnostics
    def initialize(db)
      @db = db
    end

    def structure(table)
      name = ResourceTables::ALL.find { |id| id.to_s == table }
      raise ArgumentError unless name

      indexes = @db.indexes(name)
      references = @db.foreign_key_list(name)
      @db.schema(name).map do |column, info|
        {
          column: column,
          type: info[:db_type],
          nullable: info[:allow_null],
          indexes: indexes.select { |_, index| index[:columns].include?(column) }.keys.join(", "),
          targets: references.select { |fk| fk[:columns].include?(column) }.map { |fk| fk[:table] }.join(", "),
        }
      end
    end

    def tables
      @db.fetch(<<~SQL).all
        SELECT s.relname, s.n_live_tup, pg_total_relation_size(s.relid) AS bytes,
          pg_total_relation_size(s.relid) - prev.bytes AS growth_bytes,
          s.seq_scan, s.idx_scan, s.n_live_tup >= 1000 AND s.seq_scan > coalesce(s.idx_scan,0) AS review_index
        FROM pg_stat_user_tables s LEFT JOIN LATERAL (
          SELECT bytes FROM table_sizes WHERE relation=s.relname AND day<CURRENT_DATE ORDER BY day DESC LIMIT 1
        ) prev ON true WHERE s.schemaname=current_schema() ORDER BY bytes DESC LIMIT 100
      SQL
    end

    def snapshot
      @db.transaction do
        tables.each do |row|
          @db[:table_sizes].insert_conflict.insert(day: Sequel::CURRENT_DATE, relation: row[:relname], bytes: row[:bytes])
        end
        @db[:table_sizes].where(Sequel[:day] < Date.today - 90).delete
      end
    end

    def locks
      @db.fetch(<<~SQL).all
        SELECT d.deadlocks, a.pid, a.wait_event, pg_blocking_pids(a.pid)::text AS blockers,
          EXTRACT(EPOCH FROM now()-a.query_start)::int AS seconds
        FROM pg_stat_database d LEFT JOIN pg_stat_activity a ON a.datid=d.datid AND a.wait_event_type='Lock'
        WHERE d.datname=current_database() LIMIT 50
      SQL
    end

    def explain
      raise ArgumentError unless RackApi.settings.environment == "test"

      @db.transaction(read_only: true, rollback: :always) do
        @db.run("SET LOCAL statement_timeout = '2s'")
        @db.fetch("EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) SELECT id FROM records WHERE tenant_id='sample' AND deleted_at IS NULL ORDER BY id LIMIT 25").first
      end
    end
  end
end
