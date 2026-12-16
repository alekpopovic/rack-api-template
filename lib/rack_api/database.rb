# frozen_string_literal: true

module RackApi
  module Database
    LOCK = Mutex.new

    class Counter
      def info(*)
        Thread.current[:rack_sql] += 1 if Thread.current[:rack_sql]
      end

      alias_method :warn, :info
      alias_method :error, :info
    end

    class << self
      def connect(url = ENV.fetch("DATABASE_URL"), **options)
        require "sequel"
        settings = RackApi.settings
        size = Sidekiq.server? ? settings.worker_pool : settings.db_pool
        variables = { statement_timeout: settings.statement_timeout, lock_timeout: settings.lock_timeout }
        options[:search_path] = settings.dedicated_schema if settings.dedicated_schema
        db = Sequel.connect(url, max_connections: size, connect_timeout: 3, variables: variables, logger: Counter.new, **options)
        db.extension(:pg_json)
        db.extend(SqlTracing)
        db
      end

      def pool
        LOCK.synchronize do
          if !@pool || @pid != Process.pid
            @pool = writer
            @pid = Process.pid
          end
          @pool
        end
      end

      def writer
        return connect if RackApi.settings.standbys.empty?

        require "sequel"
        [ENV.fetch("DATABASE_URL"), *RackApi.settings.standbys].each do |url|
          candidate = nil
          begin
            candidate = connect(url)
            return candidate if candidate.fetch("SHOW transaction_read_only").first.values.first == "off"
          rescue Sequel::DatabaseError
            # Probe the next configured writer without replaying a failed write.
          end
          candidate&.disconnect
        end
        unavailable!
      end

      def lag(db)
        db.fetch("SELECT CASE WHEN pg_is_in_recovery() THEN pg_wal_lsn_diff(pg_last_wal_receive_lsn(),pg_last_wal_replay_lsn()) ELSE 0 END AS bytes").get(:bytes)&.to_i
      end

      def reader(url, primary)
        require "sequel"
        db = replica(url)
        db.test_connection
        db.get(1)
        db
      rescue Sequel::DatabaseError, Sequel::PoolTimeout
        primary
      end

      def replica(url)
        LOCK.synchronize do
          @reader = connect(url) unless @reader && @reader_pid == Process.pid
          @reader_pid = Process.pid
          @reader
        end
      end

      def resource(settings, tenant, read:)
        with_connection do |primary|
          db = read && settings.replica ? reader(settings.replica, primary) : primary
          next yield(db) unless settings.rls

          db.transaction do
            db.get(Sequel.function(:set_config, "rack.tenant", tenant, true))
            yield db
          end
        end
      end

      def with_connection
        yield pool
      rescue LoadError
        unavailable!
      rescue StandardError => error
        if defined?(Sequel) && !RackApi.settings.standbys.empty? && (error.is_a?(Sequel::DatabaseDisconnectError) ||
            (error.is_a?(Sequel::DatabaseError) && error.message.include?("read-only transaction")))
          LOCK.synchronize { @pool = nil }
          unavailable!
        end
        raise unless defined?(Sequel) && [Sequel::DatabaseConnectionError, Sequel::DatabaseDisconnectError,
          Sequel::PoolTimeout].any? { |type| error.is_a?(type) }

        unavailable!
      end

      def available?
        db = pool
        ResourceTables::ALL.each { |table| db[table].select(:lock_version).limit(1).all }
        [:outbox_events, :batch_jobs, :audit_entries, :managed_keys].each { |table| db[table].select(:id).limit(1).all }
        true
      rescue StandardError, LoadError
        false
      end

      def migrate(db, only_module: nil, **options)
        require "sequel/extensions/migration"
        schema = db.get(Sequel.function(:current_schema))
        key = Digest::SHA256.hexdigest("rack-api:migrations:#{schema}")[0, 15].to_i(16)
        # Preserve Sequel’s default lock for upgrades from earlier releases.
        key = 4_966_325_471_869_609_408 if schema == "public"
        db.with_advisory_lock(key, wait: true) do
          if only_module
            dir = Modules.new.files("migrations").find { |path| File.basename(File.dirname(path)) == only_module }
            raise ArgumentError, "No active migration directory" unless dir

            next Sequel::Migrator.run(db, dir, table: :"module_#{only_module}_schema", **options)
          end
          Sequel::Migrator.run(db, File.join(ROOT, "db/migrations"), **options)
          unless options.key?(:target)
            Modules.new.files("migrations").each do |dir|
              name = File.basename(File.dirname(dir))
              Sequel::Migrator.run(db, dir, table: :"module_#{name}_schema")
            end
          end
        end
      end

      private

      def unavailable!
        raise Errors::RequestError.new("Database unavailable", status: 503, code: "STORE_UNAVAILABLE")
      end
    end
  end
end
