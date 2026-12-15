# frozen_string_literal: true

module RackApi
  class Access
    ROLES = {
      "reader" => %w[read],
      "editor" => %w[read create update delete cancel],
      "admin" => %w[*],
    }.freeze
    ACTIONS = { "bulk_delete" => "delete", "bulk_upsert" => "upsert", "events" => "read", "index" => "read", "show" => "read", "destroy" => "delete", "bulk_update" => "update",
      "retry_job" => "retry", "bulk_create" => "create" }.freeze

    attr_reader :id, :client, :limit

    def initialize(client, attributes)
      @client = client
      raise ArgumentError, "Unknown API key option" unless (attributes.keys - %w[key id role scopes expires_at revoked rate_limit]).empty?

      @id = attributes["id"]
      raise ArgumentError, "Invalid key ID" unless @id.is_a?(String) && @id.match?(/\A[\w-]{1,64}\z/)

      @actions = ROLES.fetch(attributes.fetch("role", "admin")) { raise ArgumentError, "Unknown API role" }
      @scopes = attributes.fetch("scopes", ["*"])
      raise ArgumentError, "Invalid scopes" unless @scopes.is_a?(Array) && @scopes.all?(String)

      @expires = Time.iso8601(attributes["expires_at"]) if attributes.key?("expires_at")
      @revoked = attributes.fetch("revoked", false)
      raise ArgumentError, "Invalid revoked flag" unless [true, false].include?(@revoked)

      @limit = attributes["rate_limit"]
      if attributes.key?("rate_limit") && !(@limit.is_a?(Integer) && @limit.between?(0, 1_000_000))
        raise ArgumentError, "Invalid key rate limit"
      end
    end

    def active?
      !@revoked && (!@expires || @expires > Time.now)
    end

    def allowed?(scope)
      action = scope.split(":").last
      (@actions.include?("*") || @actions.include?(action)) && (@scopes.include?("*") || @scopes.include?(scope))
    end

    class << self
      def scope(controller, action)
        "#{controller}:#{ACTIONS.fetch(action, action)}"
      end

      def audit(env, status)
        key = env["rack_api.key"]
        return unless key && env.fetch("rack_api.settings").audit_enabled

        Database.with_connection do |db|
          db[:audit_entries].insert(tenant_id: key.client, key_id: key.id, operation: env["rack_api.operation"],
            request_id: env["action_dispatch.request_id"], status: status)
        end
      rescue StandardError
        RackApi.logger.error(event: "audit_write_failed", request_id: env["action_dispatch.request_id"])
      end
    end
  end
end
