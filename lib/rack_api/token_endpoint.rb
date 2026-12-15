# frozen_string_literal: true

require "rack/auth/basic"

module RackApi
  class TokenEndpoint
    def initialize(settings)
      @settings = settings
    end

    class << self
      def key(settings, token)
        "#{settings.app_name}:oauth:#{Digest::SHA256.hexdigest(token)}"
      end
    end

    def call(env)
      req = Rack::Request.new(env)
      return reply(404, error: "not_found") unless ["", "/"].include?(req.path_info)
      return reply(405, error: "invalid_request") unless req.post?

      Middleware::Traffic.limit!(@settings, "oauth", env["REMOTE_ADDR"].to_s, 60)
      auth = Rack::Auth::Basic::Request.new(env)
      return reply(401, error: "invalid_client") unless auth.provided? && auth.basic? && auth.credentials.size == 2
      return reply(400, error: "invalid_request") unless req.media_type == "application/x-www-form-urlencoded"

      form = Rack::Utils.parse_query(env["rack.input"]&.read(4097).to_s)
      return reply(400, error: "unsupported_grant_type") unless form == { "grant_type" => "client_credentials" }

      id, secret = auth.credentials
      access = Database.with_connection { |db| KeyStore.new(db, @settings).lookup(id: id, secret: secret) }
      return reply(401, error: "invalid_client") unless access && @settings.allowed_ip?(access.client, env["REMOTE_ADDR"])

      token = SecureRandom.hex(32)
      Middleware::Traffic.redis("SET", self.class.key(@settings, token), id, "EX", 600)
      reply(200, access_token: token, token_type: "Bearer", expires_in: 600)
    end

    private

    def reply(status, payload)
      headers = { "content-type" => "application/json", "cache-control" => "no-store", "pragma" => "no-cache" }
      headers["www-authenticate"] = 'Basic realm="OAuth"' if status == 401
      [status, headers, [JSON.generate(payload)]]
    end
  end
end
