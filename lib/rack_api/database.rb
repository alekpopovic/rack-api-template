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
        db = Sequel.connect(url, max_connections: size, connect_timeout: 3, variables: variables, logger: Counter.new, **options)
        db.extension(:pg_json)
        db
      end

      def pool
        LOCK.synchronize do
          @pool = connect unless @pool && @pid == Process.pid
          @pid = Process.pid
          @pool
        end
      end

      def with_connection
        yield pool
      rescue LoadError
        unavailable!
      rescue StandardError => error
        raise unless defined?(Sequel) && [Sequel::DatabaseConnectionError, Sequel::DatabaseDisconnectError,
          Sequel::PoolTimeout].any? { |type| error.is_a?(type) }

        unavailable!
      end

      def available?
        db = pool
        ResourceTables::ALL.each { |table| db[table].select(:lock_version).limit(1).all }
        [:outbox_events, :batch_jobs, :audit_entries].each { |table| db[table].select(:id).limit(1).all }
        true
      rescue StandardError, LoadError
        false
      end

      def migrate(db, **options)
        require "sequel/extensions/migration"
        Sequel::Migrator.run(db, File.join(ROOT, "db/migrations"), use_advisory_lock: true, **options)
      end

      private

      def unavailable!
        raise Errors::RequestError.new("Database unavailable", status: 503, code: "STORE_UNAVAILABLE")
      end
    end
  end
end
