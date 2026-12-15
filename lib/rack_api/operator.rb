# frozen_string_literal: true

module RackApi
  class Operator
    class Policy
      def initialize(claims, roles)
        @claims = claims
        @roles = roles
      end

      def access?
        @roles.key?(@claims["sub"]) && Array(@claims["amr"]).include?("mfa")
      end
    end

    def initialize(app, settings)
      @app = app
      @settings = settings
      @basic = Rack::Auth::Basic.new(app, "Operations") do |user, password|
        Rack::Utils.secure_compare(Digest::SHA256.digest(user.to_s), Digest::SHA256.digest(settings.admin_user)) &
          Rack::Utils.secure_compare(Digest::SHA256.digest(password.to_s), Digest::SHA256.digest(settings.admin_password))
      end
    end

    def call(env)
      result = authenticate(env)
      env.fetch("rack.logger").warn(event: "admin_denied", status: result.first) if [401, 403].include?(result.first)
      result
    end

    private

    def authenticate(env)
      roles = @settings.operator_roles
      if roles.empty?
        env["operator.role"] = "admin"
        return @basic.call(env)
      end

      claims = Integrations::Identity.configured.authorize!(env["HTTP_AUTHORIZATION"], :access?, roles, policy: Policy)
      env["REMOTE_USER"] = claims.fetch("sub")
      env["operator.role"] = roles.fetch(claims["sub"])
      @app.call(env)
    rescue Errors::RequestError => error
      [error.status, { "www-authenticate" => "Bearer" }, []]
    end
  end
end
