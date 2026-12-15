# frozen_string_literal: true

module RackApi
  module Integrations
    class Identity
      class << self
        def configured
          @configured ||= new
        end
      end

      def initialize(issuer: ENV.fetch("OIDC_ISSUER"), audience: ENV.fetch("OIDC_AUDIENCE"),
        key: ENV["OIDC_PUBLIC_KEY_FILE"] && File.read(ENV.fetch("OIDC_PUBLIC_KEY_FILE")))
        require "jwt"
        require "pundit/error"
        require "pundit/cache_store"
        require "pundit/cache_store/null_store"
        require "pundit/context"
        @key = OpenSSL::PKey::RSA.new(key).public_key if key
        @discovery = Discovery.new(issuer) unless key
        @options = { algorithm: "RS256", iss: issuer, aud: audience, verify_iss: true, verify_aud: true,
          required_claims: %w[iss aud exp sub tenant_id] }
      end

      def authorize!(authorization, action, resource, policy:)
        scheme, token = authorization.to_s.split(" ", 2)
        raise JWT::DecodeError unless scheme == "Bearer" && token

        key = @key || @discovery.key(JWT.decode(token, nil, false).last["kid"])
        claims = JWT.decode(token, key, true, @options).first
        raise JWT::DecodeError unless %w[sub tenant_id].all? { |key| claims[key].is_a?(String) && !claims[key].empty? }

        Pundit::Context.new(user: claims).authorize(resource, query: action, policy_class: policy)
        claims
      rescue JWT::DecodeError
        raise Errors::RequestError.new("Invalid access token", status: 401, code: "TOKEN_ERROR")
      rescue Pundit::NotAuthorizedError
        raise Errors::RequestError.new("Forbidden", status: 403, code: "FORBIDDEN")
      end
    end
  end
end
