# frozen_string_literal: true

require "yaml"

module RackApi
  class Documentation
    def initialize(app, settings: RackApi.settings)
      @app = app
      document = YAML.safe_load_file(File.join(ROOT, "docs/openapi.yaml"))
      document["paths"].delete_if { |path, _| path.match?(%r{\A(/api/v1)?/examples(/|$)}) } unless settings.examples_enabled
      document["info"]["title"] = settings.app_name unless settings.app_name == "rack-api"
      if settings.jwt_enabled
        document["components"]["securitySchemes"]["Bearer"] = { "type" => "http", "scheme" => "bearer", "bearerFormat" => "JWT" }
        document["security"] = [{ "ApiKey" => [], "Bearer" => [] }]
      end
      if settings.oauth
        document["components"]["securitySchemes"]["OAuth"] = { "type" => "oauth2",
          "flows" => { "clientCredentials" => { "tokenUrl" => "/oauth/token", "scopes" => {} } } }
        document["security"] << { "OAuth" => [] }
      end
      @pages = {
        "/docs/console" => ["text/html; charset=utf-8", File.read(File.join(ROOT, "docs/console.html"))],
        "/docs/console.js" => ["text/javascript", File.read(File.join(ROOT, "docs/console.js"))],
        "/docs" => ["text/html; charset=utf-8", File.read(File.join(ROOT, "docs/index.html"))],
        "/openapi.json" => ["application/json", JSON.generate(document)],
      }
    end

    def call(env)
      type, body = @pages[env["PATH_INFO"]]
      return @app.call(env) unless body && %w[GET HEAD].include?(env["REQUEST_METHOD"])

      etag = %("#{Digest::SHA256.hexdigest(body)}")
      headers = { "etag" => etag, "cache-control" => "public, max-age=60" }
      return [304, headers, []] if env["HTTP_IF_NONE_MATCH"] == etag

      [200, headers.merge("content-type" => type), [body]]
    end
  end
end
