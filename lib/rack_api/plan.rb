# frozen_string_literal: true

module RackApi
  class Plan
    TIERS = { "free" => [1000, 10_000, 10_000_000, 50_000_000], "pro" => [100_000, 2_000_000, 1_000_000_000, 5_000_000_000],
      "enterprise" => [0, 0, 0, 0] }.freeze
    RESERVE = <<~LUA
      for i,key in ipairs(KEYS) do
        local cap = tonumber(ARGV[2*i])
        if cap > 0 and tonumber(redis.call('GET',key) or 0)+tonumber(ARGV[1]) > cap then return -1 end
      end
      local percent = 0
      for i,key in ipairs(KEYS) do
        local used = redis.call('INCRBY',key,ARGV[1])
        redis.call('EXPIRE',key,ARGV[2*i+1])
        local cap = tonumber(ARGV[2*i])
        if cap > 0 then percent = math.max(percent,math.floor(100*used/cap)) end
      end
      return percent
    LUA

    attr_reader :tier, :flags

    def initialize(tenant, options)
      @tenant = tenant
      @tier = options.fetch("tier")
      @flags = options.fetch("flags", {})
      raise ArgumentError, "Invalid flags" unless @flags.is_a?(Hash) && (@flags.values - [true, false]).empty?

      @daily, @monthly, @storage, @uploads = %w[daily monthly storage uploads].zip(TIERS.fetch(@tier)).map do |name, default|
        value = options.fetch(name, default)
        raise ArgumentError, "Invalid quota" unless value.is_a?(Integer) && value >= 0

        value
      end
    end

    def usage(app)
      values = Middleware::Traffic.redis("MGET", *keys(app))
      { tier: tier, today: values[0].to_i, month: values[1].to_i, uploaded: values[2].to_i }
    end

    def charge(app, bytes: nil)
      day, month, uploads = keys(app)
      result = if bytes
        Middleware::Traffic.redis("EVAL", RESERVE, 1, uploads, bytes, @uploads, 2_764_800)
      else
        Middleware::Traffic.redis("EVAL", RESERVE, 2, day, month, 1, @daily, 172_800, @monthly, 2_764_800)
      end
      exceeded! if result.negative?
      RackApi.logger.warn(event: "quota_warning", tenant: @tenant, percent: result) if result >= 90
    end

    def verify(db)
      return if @storage.zero?

      db.get(Sequel.function(:pg_advisory_xact_lock, Sequel.function(:hashtext, "storage:#{@tenant}")))
      size = ResourceTables::ALL.sum do |table|
        db[table].where(tenant_id: @tenant).sum(Sequel.function(:pg_column_size, :payload)).to_i
      end
      exceeded! if size > @storage
    end

    private

    def keys(app)
      date = Time.now.utc.strftime("%Y%m%d")
      ["d#{date}", "m#{date[0, 6]}", "u#{date[0, 6]}"].map { |key| "#{app}:quota:{#{@tenant}}:#{key}" }
    end

    def exceeded!
      raise Errors::RequestError.new("Tenant quota exceeded", status: 429, code: "QUOTA_EXCEEDED")
    end
  end
end
