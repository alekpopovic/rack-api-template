# frozen_string_literal: true

require "yaml"

module RackApi
  class Documentation
    def initialize(app)
      @app = app
      @pages = {
        "/docs" => ["text/html; charset=utf-8", File.read(File.join(ROOT, "docs/index.html"))],
        "/openapi.json" => ["application/json", JSON.generate(YAML.safe_load_file(File.join(ROOT, "docs/openapi.yaml")))],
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
