# frozen_string_literal: true

require "erb"

module RackApi
  class Admin
    PAGES = %w[overview clients keys jobs failed schedules webhooks audit flags database queries cache system builds].freeze
    FORMS = {
      "clients" => { "suspend" => ["tenant"] },
      "keys" => { "issue" => %w[tenant role], "rotate" => ["id"], "revoke" => ["id"] },
      "failed" => { "retry" => %w[tenant id] },
      "schedules" => { "schedule" => %w[tenant id cron], "unschedule" => %w[tenant id], "limits" => %w[tenant slots per_minute] },
      "jobs" => { "pause" => %w[tenant id], "resume" => %w[tenant id], "cancel" => %w[tenant id], "retry" => %w[tenant id] },
      "webhooks" => { "replay" => ["id"] },
      "flags" => { "flag" => %w[id enabled] },
      "cache" => { "invalidate" => %w[tenant id] },
    }.freeze
    CHOICES = { "role" => %w[reader editor admin], "enabled" => %w[true false] }.freeze

    class << self
      def build(settings)
        require "rack/session/cookie"
        Rack::Builder.new do
          use(Rack::Auth::Basic, "Operations") do |user, password|
            Rack::Utils.secure_compare(Digest::SHA256.digest(user.to_s), Digest::SHA256.digest(settings.admin_user)) &
              Rack::Utils.secure_compare(Digest::SHA256.digest(password.to_s), Digest::SHA256.digest(settings.admin_password))
          end
          use(Rack::Session::Cookie, key: "operations.session", path: "/admin", secret: settings.admin_session,
            same_site: :strict, httponly: true, secure: settings.production?, expire_after: 1800)
          run(Admin.new(settings))
        end.to_app
      end
    end

    def initialize(settings)
      @settings = settings
      @template = ERB.new(File.read(File.join(ROOT, "views/admin.erb")))
    end

    def call(env)
      request = Rack::Request.new(env)
      page = request.path_info.delete_prefix("/").presence || "overview"
      return reply(404, error: "Page not found") unless PAGES.include?(page)

      csrf = request.session[:csrf] ||= SecureRandom.hex(32)
      if request.post?
        return reply(403, error: "Read only") unless @settings.admin_write && @settings.database_enabled?
        return reply(413, error: "Too large") unless request.content_length.to_i.between?(1, 4096)

        input = parameters(request)
        return reply(403, error: "Forbidden") unless Rack::Utils.secure_compare(input.delete("csrf").to_s, csrf)
        return reply(422, error: "Invalid action") unless FORMS.fetch(page, {}).key?(input["action"])

        result = Database.with_connection { |db| Management::Execute.new(db, @settings).call(input) }
        env.fetch("rack.logger").info(event: "admin_action", action: input["action"], request_id: env["action_dispatch.request_id"])
        return reply(200, data: result)
      end
      return reply(405, error: "Unsupported method") unless request.get?

      rows = data(page, request.GET["tenant"])
      return reply(200, data: rows, csrf: csrf) if request.get_header("HTTP_ACCEPT") == "application/json"

      forms = @settings.admin_write && @settings.database_enabled? ? FORMS.fetch(page, {}) : {}
      forms = {} if ["keys", "clients"].include?(page) && !@settings.managed_keys
      nonce = SecureRandom.hex(16)
      html = @template.result_with_hash(page: page, rows: rows, forms: forms, csrf: csrf, nonce: nonce, pages: PAGES,
        choices: CHOICES, escape: ERB::Util.method(:html_escape))
      [200, { "content-type" => "text/html; charset=utf-8", "cache-control" => "no-store",
        "content-security-policy" => "default-src 'none'; style-src 'nonce-#{nonce}'; script-src 'nonce-#{nonce}'; form-action 'self'; connect-src 'self'; frame-ancestors 'none'" }, [html]]
    rescue JSON::ParserError, ArgumentError, KeyError
      reply(422, error: "Invalid parameters")
    end

    private

    def parameters(request)
      body = request.body.read(4097)
      raise ArgumentError if body.bytesize > 4096

      case request.media_type
      when "application/json"
        input = JSON.parse(body)
        raise ArgumentError unless input.is_a?(Hash)

        input.merge("csrf" => request.get_header("HTTP_X_CSRF_TOKEN"))
      when "application/x-www-form-urlencoded"
        Rack::Utils.parse_query(body)
      else
        raise ArgumentError
      end
    end

    def reply(code, payload)
      [code, { "content-type" => "application/json", "cache-control" => "no-store" }, [JSON.generate(payload)]]
    end

    def overview
      info = { application: @settings.app_name, environment: @settings.environment, writes: @settings.admin_write }
      return info.merge(database: "Disabled") unless @settings.database_enabled?

      Database.with_connection do |db|
        cutoff = Time.now - 3600
        requests = db[:audit_entries].where { created_at >= cutoff }
        info.merge(database: "Connected", requests: requests.count, errors: requests.where { status >= 500 }.count,
          active_jobs: db[:batch_jobs].where(state: BatchRepository::ACTIVE).count,
          deliveries: db[:outbox_events].where(state: "pending").count,
          failed: db[:outbox_events].where(state: "failed").count,
          pool: "#{db.pool.size} / #{db.pool.max_size}",
          recent: requests.reverse(:created_at).limit(6).select(:tenant_id, :operation, :status, :created_at).all)
      end
    end

    def data(page, tenant)
      case page
      when "overview"
        return [overview]
      when "builds"
        file = File.join(ROOT, "tmp/builds.json")
        return File.file?(file) ? JSON.parse(File.read(file)) : [{ status: "Run bin/build-history to import recent builds" }]
      when "system"
        return [{ ruby: RUBY_VERSION, rack: Rack.release, sidekiq: Sidekiq::VERSION, heap_slots: GC.stat(:heap_live_slots) }]
      when "cache"
        return [Cache::COUNTS.transform_values(&:value)]
      when "clients"
        ids = @settings.configured_clients
        ids |= Database.with_connection { |db| db[:managed_keys].distinct.select_map(:tenant_id) } if @settings.managed_keys
        return ids.map { |id| { tenant: id, limit: @settings.client_limits.fetch(id, @settings.client_limit) } }
      end
      return [{ status: "Database profile disabled" }] unless @settings.database_enabled?

      Database.with_connection { |db| records(db, page, tenant) }
    end

    def records(db, page, tenant)
      case page
      when "queries"
        return [{ status: "Enable pg_stat_statements" }] unless db.table_exists?(:pg_stat_statements)

        db[:pg_stat_statements].select(:queryid, :calls, :mean_exec_time, :total_exec_time, :rows)
          .reverse(:total_exec_time).limit(25).all
      when "database"
        [{ connections: db.pool.size, limit: db.pool.max_size, migration: db[:schema_info].get(:version) }]
      when "keys"
        db[:managed_keys].select(:id, :tenant_id, :role, :expires_at, :revoked_at).reverse(:created_at).limit(100).all
      when "schedules"
        db[:batch_schedules].order(:due).limit(100).all
      when "jobs", "failed"
        jobs = db[:batch_jobs]
        jobs = jobs.where(state: "failed") if page == "failed"
        jobs.select(:id, :tenant_id, :state, :paused, :depends_on, :processed, :matched, :updated_at).reverse(:updated_at).limit(100).all
      when "webhooks"
        db[:outbox_events].select(:id, :destination, :state, :attempts, :available_at).reverse(:created_at).limit(100).all
      when "audit"
        rows = db[:audit_entries]
        rows = rows.where(tenant_id: tenant) if tenant.is_a?(String) && tenant.present?
        rows.reverse(:created_at).limit(100).all
      when "flags"
        db[:feature_flags].order(:name).limit(100).all
      end
    end
  end
end
