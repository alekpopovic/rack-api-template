# frozen_string_literal: true

require "ipaddr"

module RackApi
  class Settings
    attr_reader :record_events, :workflow_parallelism, :examples_enabled, :jobs_enabled, :audit_enabled, :subscriptions, :client_limits, :endpoint_limits, :jwt_enabled,
      :db_pool, :worker_pool, :statement_timeout, :lock_timeout, :cache_url, :cache_ttl
    attr_reader :deprecation, :sunset, :records_enabled, :outbox_enabled, :retention_days
    attr_reader :subject_limit, :tier_limits, :ip_limit, :client_limit, :idempotency_ttl, :timeout_ms, :docs_enabled, :metrics_token, :hello_cron
    attr_reader :environment, :app_name, :log_level, :port, :min_threads,
      :max_threads, :web_concurrency, :sidekiq_concurrency, :sidekiq_timeout,
      :redis_options, :max_request_bytes, :cors_origins

    attr_reader :operator_roles, :admin_enabled, :admin_user, :admin_password, :admin_session, :admin_write,
      :managed_keys, :oauth, :key_days, :audit_days, :durable, :replica, :rls, :batch_limit,
      :dispatch_threads, :local_cache, :slow_ms, :query_budget, :allowlists, :compression

    attr_reader :dedicated_schema, :monitoring, :billing, :customers, :prices, :stripe_secret, :storage, :realtime_key, :claim_rules, :priorities, :field_cipher, :admin_idle, :cache_nodes, :maintenance, :max_inflight, :operation_timeouts, :plans, :dedicated_tenant, :standbys, :archive_months

    def platform
      @dedicated_tenant = @env["DEDICATED_TENANT"].presence
      @dedicated_schema = @env["DEDICATED_SCHEMA"].presence
      if @dedicated_schema && (!@dedicated_tenant || !@dedicated_schema.match?(/\Atenant_[a-z0-9_]{1,48}\z/))
        raise ArgumentError, "Invalid dedicated schema"
      end
      @monitoring = boolean("MONITORING_ENABLED", false)
      @billing = boolean("BILLING_ENABLED", false)
      if @billing
        @customers = JSON.parse(required("STRIPE_CUSTOMERS"))
        @prices = JSON.parse(required("STRIPE_PRICES"))
        @stripe_secret = required("STRIPE_WEBHOOK_SECRET", minimum: 24)
        unless [@customers, @prices].all? { |map| map.is_a?(Hash) && map.values.uniq.size == map.size && map.values.all? { |v| v.is_a?(String) && !v.empty? } } &&
            (@prices.keys - Plan::TIERS.keys).empty?
          raise ArgumentError, "Invalid billing mapping"
        end
      end
      @storage = boolean("STORAGE_ENABLED", false)
      @claim_rules = JSON.parse(@env.fetch("OIDC_RULES", "{}"))
      unless @claim_rules.is_a?(Hash) && @claim_rules.values.all? { |rule| rule.is_a?(Hash) && (rule.keys - %w[role team verified mfa expires_at]).empty? }
        raise ArgumentError, "Invalid OIDC_RULES"
      end
      @claim_rules.each_value do |rule|
        raise ArgumentError, "Invalid expiry" if rule.key?("expires_at") && !rule["expires_at"].is_a?(Integer)
        raise ArgumentError, "Invalid MFA setting" if rule.key?("mfa") && ![true, false].include?(rule["mfa"])
      end
      @priorities = limits("TENANT_PRIORITIES")
      @record_events = boolean("RECORD_EVENT_STORE", false)
      @field_cipher = FieldCipher.new(@env["FIELD_KEYRING_FILE"].presence, @env.fetch("ENCRYPTED_FIELDS", "").split(","))
      @admin_idle = integer("ADMIN_IDLE_SECONDS", 1800, 60..86_400)
      @cache_nodes = @env.fetch("CACHE_CLUSTER_NODES", "").split(",")
      @maintenance = boolean("MAINTENANCE_MODE", false)
      @max_inflight = integer("MAX_INFLIGHT", 0, 0..100_000)
      @operation_timeouts = limits("OPERATION_TIMEOUTS")
      @plans = JSON.parse(@env.fetch("CLIENT_PLANS", "{}")).to_h { |id, options| [id, Plan.new(id, options)] }
      @standbys = @env.fetch("WRITER_CANDIDATES", "").split(",")
      @archive_months = integer("ARCHIVE_MONTHS", 0, 0..120)
      @admin_enabled = boolean("ADMIN_ENABLED", false)
      @admin_write = boolean("ADMIN_WRITE", false)
      @managed_keys = boolean("MANAGED_KEYS", false)
      @oauth = boolean("OAUTH_CLIENT_CREDENTIALS", false)
      @key_days = integer("KEY_DAYS", 90, 1..365)
      @audit_days = integer("AUDIT_DAYS", 0, 0..3650)
      @durable = boolean("DURABLE_IDEMPOTENCY", false)
      @replica = @env["READ_DATABASE_URL"].presence
      @rls = boolean("TENANT_RLS", false)
      @batch_limit = integer("TENANT_BATCH_LIMIT", 2, 1..64)
      @dispatch_threads = integer("OUTBOX_THREADS", 1, 1..16)
      @local_cache = integer("LOCAL_CACHE_SIZE", 0, 0..10_000)
      @slow_ms = integer("SLOW_SQL_MS", 200, 1..60_000)
      @query_budget = integer("SQL_QUERY_BUDGET", 25, 1..1000)
      @compression = boolean("HTTP_COMPRESSION", false)
      @allowlists = networks
      raise ArgumentError, "READ_DATABASE_URL must target a PostgreSQL instance" if @replica && !@replica.match?(%r{\Apostgres(ql)?://})
    end

    def networks
      value = JSON.parse(@env.fetch("CLIENT_NETWORKS", "{}"))
      raise ArgumentError unless value.is_a?(Hash)

      value.transform_values do |list|
        raise ArgumentError unless list.is_a?(Array)

        list.map { |cidr| IPAddr.new(cidr) }
      end
    rescue StandardError
      raise ArgumentError, "Invalid CLIENT_NETWORKS", cause: nil
    end

    def allowed_ip?(tenant, address)
      list = allowlists[tenant]
      !list || list.any? { |network| network.include?(IPAddr.new(address.to_s)) }
    rescue IPAddr::InvalidAddressError
      false
    end

    def configured_clients
      @clients.values.map(&:client).uniq.sort
    end

    private :platform, :networks

    def initialize(env)
      @env = env.to_h.freeze
      @environment = @env.fetch("RACK_ENV", "development")
      unless %w[development test production].include?(@environment)
        raise ArgumentError, "RACK_ENV must be development, test, or production"
      end
      platform
      @examples_enabled = boolean("EXAMPLES_ENABLED", true)
      @jobs_enabled = boolean("JOBS_ENABLED", false)
      @audit_enabled = boolean("AUDIT_ENABLED", false)
      @jwt_enabled = boolean("JWT_ENABLED", false)
      @client_limits = limits("CLIENT_LIMITS")
      @endpoint_limits = limits("ENDPOINT_LIMITS")
      @subscriptions = Subscriptions.new(@env)
      @cache_url = @env["CACHE_REDIS_URL"]
      @cache_ttl = integer("CACHE_TTL", 0, 0..86_400)
      @statement_timeout = integer("DB_STATEMENT_MS", 10_000, 0..3_600_000)
      @lock_timeout = integer("DB_LOCK_MS", 2000, 0..60_000)
      @records_enabled = boolean("RECORDS_ENABLED", false)
      @outbox_enabled = boolean("OUTBOX_ENABLED", false)
      @retention_days = integer("RETENTION_DAYS", 0, 0..3650)
      required("DATABASE_URL") if database_enabled?
      if @outbox_enabled && @subscriptions.empty?
        required("WEBHOOK_URL")
        required("WEBHOOK_SECRET", minimum: 32)
      end
      if @env["V1_DEPRECATION"] || @env["V1_SUNSET"]
        start = Time.iso8601(required("V1_DEPRECATION"))
        finish = Time.iso8601(required("V1_SUNSET"))
        raise ArgumentError, "V1_SUNSET must follow V1_DEPRECATION" unless finish > start

        @deprecation = "@#{start.to_i}"
        @sunset = finish.httpdate
      end
      @subject_limit = integer("RATE_LIMIT_SUBJECT", 0, 0..1_000_000)
      @tier_limits = limits("RATE_LIMIT_TIERS")
      @ip_limit = integer("RATE_LIMIT_IP", 0, 0..1_000_000)
      @client_limit = integer("RATE_LIMIT_CLIENT", 0, 0..1_000_000)
      @timeout_ms = integer("REQUEST_TIMEOUT_MS", 15_000, 100..120_000)
      @idempotency_ttl = integer("IDEMPOTENCY_TTL", 0, 0..86_400)
      @docs_enabled = boolean("DOCS_ENABLED", environment == "development")
      @metrics_token = @env["METRICS_TOKEN"].to_s
      required("METRICS_TOKEN", minimum: 32) unless @metrics_token.empty?
      @hello_cron = @env.fetch("HELLO_CRON", "0 * * * * *")
      @app_name = @env.fetch("APP_NAME", "rack-api")
      @log_level = @env.fetch("LOG_LEVEL", "INFO").upcase
      unless %w[DEBUG INFO WARN ERROR FATAL].include?(@log_level)
        raise ArgumentError, "LOG_LEVEL must be DEBUG, INFO, WARN, ERROR, or FATAL"
      end
      @port = integer("PORT", 3000, 1..65_535)
      @min_threads = integer("MIN_THREADS", 5)
      @max_threads = integer("MAX_THREADS", 5)
      raise ArgumentError, "MIN_THREADS must not exceed MAX_THREADS" if @min_threads > @max_threads

      @web_concurrency = integer("WEB_CONCURRENCY", 0, 0..128)
      @sidekiq_concurrency = integer("SIDEKIQ_CONCURRENCY", 5)
      @db_pool = integer("DB_POOL", @max_threads)
      @workflow_parallelism = integer("WORKFLOW_PARALLELISM", @sidekiq_concurrency.clamp(1, 20), 1..100)
      @worker_pool = integer("WORKER_DB_POOL", @sidekiq_concurrency)
      @sidekiq_timeout = integer("SIDEKIQ_TIMEOUT", 25)
      @max_request_bytes = integer("MAX_REQUEST_BYTES", 1_048_576, 1..100_000_000)
      @sidekiq_web_enabled = boolean("SIDEKIQ_WEB_ENABLED", @environment == "development")
      @example_jobs_enabled = boolean("ENABLE_EXAMPLE_JOBS", @environment == "development")
      @cors_origins = @env.fetch("CORS_ORIGINS", "").split(",").map(&:strip).reject(&:empty?).freeze
      if production? && @cors_origins.include?("*")
        raise ArgumentError, "CORS_ORIGINS must list explicit origins in production"
      end

      redis_url = @env.fetch("REDIS_URL", "redis://127.0.0.1:6379")
      begin
        url = URI.parse(redis_url)
        raise URI::InvalidURIError unless %w[redis rediss].include?(url.scheme) && url.host
      rescue URI::InvalidURIError
        raise ArgumentError, "REDIS_URL must be a valid redis:// or rediss:// URL", cause: nil
      end
      sentinel = @env.fetch("REDIS_SENTINELS", "").split(",")
      options = {}
      unless sentinel.empty?
        raise ArgumentError, "Invalid REDIS_SENTINELS" unless sentinel.all? { |address| address.match?(%r{\Arediss?://[\w.-]+:\d+\z}) }

        options = { sentinels: sentinel }
      end
      @redis_options = { **options, url: redis_url, db: integer("REDIS_DB", 1, 0..15), network_timeout: integer("REDIS_NETWORK_TIMEOUT", 2, 1..60), pool_timeout: integer("REDIS_POOL_TIMEOUT", 2, 1..60) }.freeze
    end

    def plan(tenant)
      return plans[tenant] unless billing && customers.key?(tenant)

      tier = Database.with_connection { |db| db[:subscriptions].where(tenant_id: tenant).get(:tier) }
      Plan.new(tenant, { "tier" => tier || "free" })
    end

    def database_enabled?
      @billing || @managed_keys || @durable || @audit_days.positive? || @jobs_enabled || @audit_enabled || @records_enabled || @outbox_enabled || @retention_days.positive?
    end

    def production?
      environment == "production"
    end

    def sidekiq_web_enabled?
      @sidekiq_web_enabled
    end

    def example_jobs_enabled?
      @example_jobs_enabled
    end

    def api_key
      required("CLIENT_API_KEY", minimum: 32)
    end

    def sidekiq_web_username
      required("SIDEKIQ_WEB_USERNAME")
    end

    def sidekiq_web_password
      required("SIDEKIQ_WEB_PASSWORD", minimum: production? ? 16 : 1)
    end

    def sidekiq_web_session_secret
      required("SIDEKIQ_WEB_SESSION_SECRET", minimum: 64)
    end

    def client_for(key)
      access_for(key)&.client
    end

    def access_for(key)
      digest = Digest::SHA256.digest(key)
      found = nil
      @clients.each { |hash, id| found = id if Rack::Utils.secure_compare(hash, digest) }
      found if found&.active?
    end

    def validate_http!
      @realtime_key = required("CENTRIFUGO_CLIENT_TOKEN_HMAC_SECRET_KEY", minimum: 32) if boolean("REALTIME_ENABLED", false)
      if @jwt_enabled
        required("OIDC_ISSUER")
        required("OIDC_AUDIENCE")
      end
      if @admin_enabled
        @operator_roles = JSON.parse(@env.fetch("ADMIN_SUBJECTS", "{}"))
        unless @operator_roles.is_a?(Hash) && (@operator_roles.values - %w[reader admin]).empty?
          raise ArgumentError, "Invalid ADMIN_SUBJECTS"
        end
        if @operator_roles.empty?
          @admin_user = required("ADMIN_USERNAME")
          @admin_password = required("ADMIN_PASSWORD", minimum: 24)
        else
          required("OIDC_ISSUER")
          required("OIDC_AUDIENCE")
        end
        @admin_session = required("ADMIN_SESSION_SECRET", minimum: 64)
      end
      raise ArgumentError, "OAuth requires managed keys" if @oauth && !@managed_keys
      @clients = clients
      if sidekiq_web_enabled?
        sidekiq_web_username
        sidekiq_web_password
        sidekiq_web_session_secret
      end
      self
    end

    private

    def limits(name)
      value = JSON.parse(@env.fetch(name, "{}"))
      raise ArgumentError unless value.is_a?(Hash) && value.values.all? { |n| n.is_a?(Integer) && n.between?(0, 1_000_000) }

      value.freeze
    rescue JSON::ParserError, ArgumentError
      raise ArgumentError, "Invalid #{name}", cause: nil
    end

    def clients
      keys = JSON.parse(@env.fetch("CLIENT_API_KEYS", "{}"))
      raise ArgumentError, "Invalid CLIENT_API_KEYS" unless keys.is_a?(Hash)

      if keys.empty? || !@env["CLIENT_API_KEY"].to_s.empty?
        raise ArgumentError, "Reserved default client" if keys.key?("default")

        keys["default"] = [api_key]
      end
      keys.each_with_object({}) do |(client, values), hashes|
        unless client.match?(/\A[a-zA-Z0-9_-]{1,64}\z/) && values.is_a?(Array) && !values.empty?
          raise ArgumentError, "Invalid CLIENT_API_KEYS"
        end
        ids = []
        values.each do |entry|
          value = entry.is_a?(Hash) ? entry["key"] : entry
          raise ArgumentError, "Invalid CLIENT_API_KEYS" unless value.is_a?(String) && value.strip.length >= 32

          digest = Digest::SHA256.digest(value)
          raise ArgumentError, "Duplicate API key" if hashes.key?(digest)

          access = Access.new(client, entry.is_a?(Hash) ? entry : { "id" => digest.unpack1("H*")[0, 16] })
          raise ArgumentError, "Duplicate key ID" if ids.include?(access.id)

          ids << access.id
          hashes[digest] = access
        end
      end.freeze
    rescue JSON::ParserError
      raise ArgumentError, "Invalid CLIENT_API_KEYS", cause: nil
    end

    def required(name, minimum: 1)
      value = @env[name]
      unless value && value.strip.length >= minimum
        raise ArgumentError, "#{name} must contain at least #{minimum} characters"
      end
      value
    end

    def integer(name, default, range = 1..1024)
      value = Integer(@env.fetch(name, default).to_s, 10)
      raise ArgumentError unless range.cover?(value)

      value
    rescue ArgumentError, TypeError
      raise ArgumentError, "#{name} must be an integer in #{range}"
    end

    def boolean(name, default)
      value = @env.fetch(name, default.to_s)
      raise ArgumentError, "#{name} must be true or false" unless %w[true false].include?(value)

      value == "true"
    end
  end
end
