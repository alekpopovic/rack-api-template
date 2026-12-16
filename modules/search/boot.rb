# frozen_string_literal: true

require_relative "reindex_job"

module RackApi
  class Search
    attr_reader :path

    def initialize(tenant, connection: nil)
      @path = "/indexes/rack_#{Digest::SHA256.hexdigest(JSON.generate([RackApi.settings.app_name, tenant]))}"
      @connection = connection
    end

    def suggest(query, repo)
      raise ArgumentError unless query.is_a?(String) && query.size.between?(1, 128)

      begin
        result = send_json(:post, "/search", q: query, facets: ["prefix"], limit: 20)
        ids = result.fetch("hits").map { |hit| hit.fetch("id") }
        rows = repo.call(ids)
        Cache.redis("INCR", "search:#{path}:#{rows.empty? ? 'empty' : 'hits'}")
        rows
      rescue IOError, JSON::ParserError, KeyError
        yield(query)
      end
    end

    def rebuild(rows, synonyms: {})
      send_json(:patch, "/settings", searchableAttributes: ["external_id"], filterableAttributes: ["prefix"],
        synonyms: synonyms, rankingRules: %w[words typo proximity attribute sort exactness])
      send_json(:delete, "/documents", nil)
      rows.each_slice(500) do |batch|
        send_json(:post, "/documents?primaryKey=id", batch.map do |row|
          { id: row[:id], external_id: row[:external_id], prefix: row[:external_id][0].downcase }
        end)
      end
    end

    private

    def send_json(method, suffix, data)
      require "faraday" unless @connection
      @connection ||= Faraday.new(url: ENV.fetch("MEILI_URL"), request: { timeout: 3, open_timeout: 1 },
        headers: { "Authorization" => "Bearer #{ENV.fetch("MEILI_KEY")}", "Content-Type" => "application/json" })
      response = @connection.run_request(method, path + suffix, data && JSON.generate(data), {})
      raise IOError unless response.success?

      JSON.parse(response.body)
    rescue StandardError => error
      raise unless defined?(Faraday::Error) && error.is_a?(Faraday::Error)

      raise IOError, "Search unavailable", cause: nil
    end
  end
end
