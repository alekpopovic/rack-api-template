# frozen_string_literal: true

require "erb"

module RackApi
  class Admin
    PAGES = %w[overview sessions search clients keys jobs failed history schedules webhooks attempts billing files audit flags database tables locks queries indexes backups edges cache system modules alerts builds].freeze
    FORMS = {
      "files" => { "restore_file" => %w[tenant id version] },
      "clients" => { "suspend" => ["tenant"] },
      "keys" => { "issue" => %w[tenant role scopes], "rotate" => ["id"], "revoke" => ["id"] },
      "edges" => { "chain" => %w[tenant id ids condition] },
      "failed" => { "retry" => %w[tenant id] },
      "schedules" => { "preview" => ["cron"], "schedule" => %w[tenant id cron], "unschedule" => %w[tenant id], "limits" => %w[tenant slots per_minute] },
      "jobs" => { "cancel_many" => %w[tenant ids], "retry_many" => %w[tenant ids], "pause" => %w[tenant id], "resume" => %w[tenant id], "cancel" => %w[tenant id], "retry" => %w[tenant id] },
      "webhooks" => { "replay" => ["id"] },
      "flags" => { "flag" => %w[id enabled] },
      "cache" => { "invalidate" => %w[tenant id] },
    }.freeze
    CHOICES = { "condition" => %w[completed failed always], "role" => %w[reader editor admin], "enabled" => %w[true false] }.freeze

    class << self
      def build(settings)
        require "rack/session/cookie"
        Rack::Builder.new do
          use(Operator, settings)
          use(Rack::Session::Cookie, key: "operations.session", path: "/admin", secret: settings.admin_session,
            same_site: :strict, httponly: true, secure: settings.production?, expire_after: settings.admin_idle)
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
      if request.get? && page == "app.webmanifest"
        manifest = { name: "Rack Operations", short_name: "Rack Ops", start_url: "/admin/overview", scope: "/admin/", display: "standalone",
          icons: [{ src: "/admin/console-icon.svg", type: "image/svg+xml", sizes: "any" }] }
        return [200, { "content-type" => "application/manifest+json" }, [JSON.generate(manifest)]]
      end
      if request.get? && %w[console-worker.js console-icon.svg].include?(page)
        type = page.end_with?(".js") ? "text/javascript" : "image/svg+xml"
        return [200, { "content-type" => type }, [File.read(File.join(ROOT, "views", page))]]
      end
      if request.get? && %w[admin.css chart.js workspace.css workspace.js].include?(page)
        path = File.join(ROOT, "tmp/console", page)
        return [200, { "content-type" => page.end_with?("js") ? "text/javascript" : "text/css" }, [File.read(path)]] if File.file?(path)
      end
      return reply(404, error: "Page not found") unless PAGES.include?(page) || page == "preferences"

      actor = env.fetch("REMOTE_USER")
      unless request.session[:actor] == actor
        request.session.clear
        request.session[:actor] = actor
        env.fetch("rack.logger").info(event: "admin_login", operator: actor, role: env["operator.role"])
      end
      csrf = request.session[:csrf] ||= SecureRandom.hex(32)
      if @settings.database_enabled? && request.get_header("HTTP_ACCEPT") != "text/event-stream"
        Database.with_connection do |db|
          seen = Time.now
          db[:operator_activity].insert_conflict(target: :fingerprint, update: { seen: seen })
            .insert(fingerprint: Digest::SHA256.hexdigest(csrf), actor: actor, role: env["operator.role"], seen: seen)
        end
      end
      writable = @settings.admin_write && @settings.database_enabled? && env["operator.role"] == "admin"
      report_key = "#{@settings.app_name}:report:#{Digest::SHA256.hexdigest(actor)}"
      if page == "audit" && request.get? && request.GET["report"] == "latest"
        return export(JSON.parse(Cache.redis("GET", report_key) || "[]"))
      end
      if page == "preferences"
        key = "#{@settings.app_name}:admin:#{Digest::SHA256.hexdigest(actor)}"
        return reply(200, language: Cache.redis("GET", key)) if request.get?
        return reply(403, error: "Forbidden") unless request.post? && Rack::Utils.secure_compare(request.get_header("HTTP_X_CSRF_TOKEN").to_s, csrf)

        language = request.GET.fetch("language")
        raise ArgumentError unless %w[sr en].include?(language)

        return reply(200, saved: Cache.redis("SET", key, language, "EX", 2_592_000))
      end
      if request.post?
        return reply(403, error: "Read only") unless writable
        return reply(413, error: "Too large") unless request.content_length.to_i.between?(1, 4096)

        input = parameters(request)
        return reply(403, error: "Forbidden") unless Rack::Utils.secure_compare(input.delete("csrf").to_s, csrf)
        if page == "audit" && input["action"] == "report"
          args = input.values_at("tenant", "group", "days")
          AuditReportJob.validate(*args, @settings)
          delay = Integer(input.fetch("delay"))
          raise ArgumentError unless delay.between?(1, 1440)

          AuditReportJob.perform_in(delay * 60, report_key, *args)
          return reply(202, data: "Scheduled")
        end
        if page == "alerts" && input["action"] == "explain" && defined?(Assistant) && Modules.new.enabled.include?("ai")
          env.fetch("rack.logger").info(event: "admin_action", operator: actor, action: "explain")
          return Assistant.report(input, @settings)
        end
        if page == "edges" && input["action"] == "workflow" && workflow_enabled?
          tenant = input.fetch("tenant")
          definition = input.fetch("definition")
          raise ArgumentError unless tenant.is_a?(String) && tenant.match?(/\A[\w-]{1,64}\z/) && [nil, tenant].include?(@settings.dedicated_tenant)
          raise ArgumentError unless definition.is_a?(String) && JSON.parse(definition).is_a?(Hash)

          id = Database.with_connection { |db| WorkflowRun.new(db, tenant).start(definition) }
          env.fetch("rack.logger").info(event: "admin_action", operator: actor, action: "workflow", id: id)
          return reply(200, data: id)
        end
        return reply(422, error: "Invalid action") unless FORMS.fetch(page, {}).key?(input["action"])

        result = Database.with_connection { |db| Management::Execute.new(db, @settings).call(input) }
        env.fetch("rack.logger").info(event: "admin_action", operator: env["REMOTE_USER"], action: input["action"], request_id: env["action_dispatch.request_id"])
        return reply(200, data: result)
      end
      return reply(405, error: "Unsupported method") unless request.get?

      rows = data(page, request.GET)
      rows.first[:writes] = writable if page == "overview"
      if page == "overview" && request.get_header("HTTP_ACCEPT") == "text/event-stream"
        stream = "retry: 5000\ndata: #{JSON.generate(rows.first.except(:recent))}\n\n"
        return [200, { "content-type" => "text/event-stream", "cache-control" => "no-store" }, [stream]]
      end
      if page == "audit"
        return export(rows) if request.GET["format"] == "csv"
        return reply(200, data: rows) if request.GET["format"] == "json"
      end
      return reply(200, data: rows, csrf: csrf) if request.get_header("HTTP_ACCEPT") == "application/json"

      forms = writable ? FORMS.fetch(page, {}) : {}
      forms = {} if ["keys", "clients"].include?(page) && !@settings.managed_keys
      forms = {} if page == "files" && !@settings.storage
      nonce = SecureRandom.hex(16)
      html = @template.result_with_hash(layout_key: Digest::SHA256.hexdigest([@settings.app_name, actor].join("\0")), page: page, rows: rows, forms: forms, csrf: csrf, nonce: nonce, pages: PAGES,
        writable: writable, report_params: request.GET,
        workflow_enabled: writable && workflow_enabled?,
        models: page == "alerts" && writable && defined?(Assistant) && Modules.new.enabled.include?("ai") ? Assistant.models : [],
        choices: CHOICES, escape: ERB::Util.method(:html_escape))
      [200, { "content-type" => "text/html; charset=utf-8", "cache-control" => "no-store",
        "content-security-policy" => "default-src 'none'; manifest-src 'self'; worker-src 'self'; img-src 'self'; style-src 'self' 'nonce-#{nonce}'; script-src 'nonce-#{nonce}'; form-action 'self'; connect-src 'self'; frame-ancestors 'none'" }, [html]]
    rescue JSON::ParserError, ArgumentError, KeyError
      reply(422, error: "Invalid parameters")
    end

    private

    def workflow_enabled?
      defined?(WorkflowRun) && @settings.jobs_enabled && Modules.new.enabled.include?("jobs")
    end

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

    def overview(period)
      info = { application: @settings.app_name, environment: @settings.environment, writes: @settings.admin_write }
      return info.merge(database: "Disabled") unless @settings.database_enabled?

      Database.with_connection do |db|
        minutes = { "15" => 15, "1440" => 1440 }.fetch(period, 60)
        cutoff = Time.now - minutes * 60
        earlier = cutoff - minutes * 60
        previous = db[:audit_entries].where { (created_at >= earlier) & (created_at < cutoff) }.count
        requests = db[:audit_entries].where { created_at >= cutoff }
        info.merge(database: "Connected", previous: previous, minutes: minutes, requests: requests.count, errors: requests.where { status >= 500 }.count,
          active_jobs: db[:batch_jobs].where(state: BatchRepository::ACTIVE).count,
          deliveries: db[:outbox_events].where(state: "pending").count,
          failed: db[:outbox_events].where(state: "failed").count,
          pool: "#{db.pool.size} / #{db.pool.max_size}",
          recent: requests.reverse(:created_at).limit(6).select(:tenant_id, :operation, :status, :created_at).all)
      end
    end

    def export(rows)
      fields = rows.first&.keys || []
      csv = [fields, *rows.map(&:values)].map do |row|
        row.map do |value|
          text = value.to_s.gsub('"', '""')
          text = "'#{text}" if text.match?(/\A[[:space:]]*[=+@-]/)
          %("#{text}")
        end.join(",")
      end.join("\r\n")
      [200, { "content-type" => "text/csv", "content-disposition" => "attachment", "cache-control" => "no-store" }, [csv]]
    end

    def data(page, filters)
      case page
      when "overview"
        return [overview(filters["minutes"])]
      when "search"
        term = filters["q"]
        return [] unless term.is_a?(String) && term.match?(/\A[\w-]{1,128}\z/)

        rows = []
        Modules.new.catalog.each do |name, spec|
          rows << { resource: "module", tenant: nil, reference: name } if name.include?(term.downcase)
          (spec.fetch("settings").keys + spec.fetch("credentials")).each do |key|
            rows << { resource: "setting", tenant: name, reference: key } if key.include?(term.upcase)
          end
        end
        (@settings.configured_clients | @settings.plans.keys).each do |client|
          rows << { resource: "client", tenant: client, reference: client } if client.include?(term)
        end
        return rows.take(50) unless @settings.database_enabled?

        return rows.take(50) + Database.with_connection { |db| records(db, page, filters) }
      when "backups"
        history = File.join(ROOT, "tmp/dr.jsonl")
        if File.file?(history)
          return File.readlines(history).last(50).reverse.map do |line|
            row = JSON.parse(line)
            row.merge("overdue" => Time.now.to_i - row.fetch("time") > 86_400)
          end
        end
        file = File.join(ROOT, "tmp/recovery.log")
        return File.file?(file) ? File.readlines(file).last(50).reverse.map { |date| { verified_restore: date.strip } } : []
      when "files"
        return [{ status: "Select a tenant with storage enabled" }] unless @settings.storage && filters["tenant"].present?

        return Files.new(filters.fetch("tenant")).versions
      when "modules"
        registry = Modules.new
        return registry.catalog.map do |id, spec|
          active = registry.enabled.include?(id)
          { name: id, version: spec.fetch("version", "1.0.0"), active: active, requires: spec.fetch("requires"),
            missing: spec.fetch("credentials").select { |key| ENV[key].blank? }, command: "bin/module #{active ? 'disable' : 'install'} #{id}" }
        end
      when "builds"
        file = File.join(ROOT, "tmp/builds.json")
        return File.file?(file) ? JSON.parse(File.read(file)) : [{ status: "Run bin/build-history to import recent builds" }]
      when "system"
        return RequestLog.recent if filters["stream"] == "requests"

        file = File.join(ROOT, "tmp/resources.json")
        resources = File.file?(file) ? JSON.parse(File.read(file)) : []
        return [{ services: resources, ruby: RUBY_VERSION, rack: Rack.release, sidekiq: Sidekiq::VERSION, heap_slots: GC.stat(:heap_live_slots),
          cpu_seconds: Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID).round(3),
          memory: File.file?("/proc/self/status") && File.readlines("/proc/self/status").grep(/^VmRSS/).first,
          disk: File.executable?("/bin/df") && IO.popen(["/bin/df", "-h", "."], &:readlines).last }]
      when "cache"
        stats = Cache.redis("INFO").to_s.lines.to_h { |line| [line.partition(":").first, line.partition(":").last.strip] }
        hits = stats["keyspace_hits"].to_i
        total = hits + stats["keyspace_misses"].to_i
        return [Cache::COUNTS.transform_values(&:value).merge(stats.slice("used_memory_human", "connected_clients"),
          local_entries: Cache::LOCAL.size, inefficient: Cache.inefficient, hit_percent: total.positive? && (100.0 * hits / total).round(2))]
      when "clients"
        ids = @settings.configured_clients
        ids |= Database.with_connection { |db| db[:managed_keys].distinct.select_map(:tenant_id) } if @settings.managed_keys
        return (ids | @settings.plans.keys).map do |id|
          usage = @settings.plan(id)&.usage(@settings.app_name) || { tier: "standard", today: nil, month: nil, uploaded: nil }
          { tenant: id, limit: @settings.client_limits.fetch(id, @settings.client_limit) }.merge(usage)
        end
      end
      return [{ status: "Database profile disabled" }] unless @settings.database_enabled?

      Database.with_connection { |db| records(db, page, filters) }
    end

    def records(db, page, filters)
      case page
      when "sessions"
        db[:operator_activity].where(Sequel[:seen] > Time.now - @settings.admin_idle).reverse(:seen).select(:actor, :role, :seen).limit(100).all
      when "search"
        term = filters["q"]
        events = db[:outbox_events].where(id: term).select_map(:id).map do |id|
          { resource: "event", tenant: nil, reference: id }
        end
        events + { batch_jobs: :id, managed_keys: :id, audit_entries: :request_id, records: :external_id }.flat_map do |table, key|
          db[table].where(Sequel.|({ key => term }, tenant_id: term)).select(:tenant_id, key).limit(20).all.map do |row|
            { resource: table, tenant: row[:tenant_id], reference: row[key] }
          end
        end
      when "alerts"
        db[:audit_entries].where { status >= 400 }.reverse(:id).select(:id, :created_at, :operation, :status, :request_id).limit(100).all
      when "billing"
        snapshot = File.join(ROOT, "tmp/revenue.json")
        return JSON.parse(File.read(snapshot)) if filters["report"] == "recurring" && File.file?(snapshot)

        db[:billing_events].select_group(:tenant_id, :currency, :kind).select_append { [count(:id).as(:events), sum(:paid).as(:paid_minor_units)] }.limit(100).all
      when "history"
        db[:job_transitions].reverse(:id).limit(100).all
      when "edges"
        db[:job_edges].order(:child).limit(100).all
      when "tables"
        diagnostics = Diagnostics.new(db)
        filters["table"].present? ? diagnostics.structure(filters["table"]) : diagnostics.tables
      when "locks"
        Diagnostics.new(db).locks
      when "indexes"
        db[:pg_stat_user_indexes].select(:relname, :indexrelname, :idx_scan, Sequel.lit("idx_scan = 0 AS unused_since_reset")).order(:idx_scan).limit(50).all
      when "queries"
        return [{ status: "Enable pg_stat_statements" }] unless db.table_exists?(:pg_stat_statements)

        db[:pg_stat_statements].select(:queryid, :calls, :mean_exec_time, :total_exec_time, :rows, (Sequel[:mean_exec_time] >= @settings.slow_ms).as(:slow))
          .reverse(:total_exec_time).limit(25).all
      when "database"
        [{ connections: db.pool.size, busy: db.pool.respond_to?(:allocated) ? db.pool.allocated.size : nil, limit: db.pool.max_size, lag_bytes: Database.lag(@settings.replica ? Database.reader(@settings.replica, db) : db), migration: db[:schema_info].get(:version) }]
      when "keys"
        usage = db[:audit_entries].group(:key_id).select(:key_id, Sequel.function(:max, :created_at).as(:last)).to_hash(:key_id, :last)
        db[:managed_keys].select(:id, :tenant_id, :role, :scopes, :expires_at, :revoked_at).reverse(:created_at).limit(100).all.map do |key|
          key.merge(last_used: usage[key[:id]], expires_soon: key[:expires_at] && key[:expires_at] < Time.now + 604_800)
        end
      when "schedules"
        db[:batch_schedules].order(:due).limit(100).all
      when "jobs", "failed"
        jobs = db[:batch_jobs]
        jobs = jobs.where(state: "failed") if page == "failed"
        jobs.select(:id, :tenant_id, :state, :paused, :depends_on, :processed, :matched,
          Sequel.function(:jsonb_array_length, :items).as(:total),
          Sequel.lit("ceil(extract(epoch from now()-created_at)*(jsonb_array_length(items)-processed)/nullif(processed,0)) AS eta_seconds"), :updated_at).reverse(:updated_at).limit(100).all
      when "attempts"
        attempts = db[:delivery_attempts]
        attempts = attempts.where(event_id: filters["event_id"]) if filters["event_id"].present?
        attempts.reverse(:id).limit(100).all
      when "webhooks"
        db[:outbox_events].select(:id, :destination, :state, :attempts, :available_at).reverse(:created_at).limit(100).all
      when "audit"
        if filters["group"]
          return AuditReportJob.rows(db, *filters.values_at("tenant", "group", "days"), @settings)
        end
        rows = db[:audit_entries]
        { "tenant" => :tenant_id, "request_id" => :request_id, "operation" => :operation, "status" => :status }.each do |name, field|
          value = filters[name]
          next if value.blank?

          rows = rows.where(field => (name == "status" ? Integer(value, 10) : String(value)))
        end
        rows.reverse(:created_at).limit(100).all
      when "flags"
        db[:feature_flags].order(:name).limit(100).all
      end
    end
  end
end
