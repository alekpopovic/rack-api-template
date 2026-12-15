# frozen_string_literal: true

require "json"
require "net/http"

class RackApiClient
  OPERATIONS = JSON.parse('OPERATIONS_JSON').freeze
  def initialize(base, key)
    @uri = URI(base)
    @key = key
  end

  def call(operation, id: nil, body: nil, headers: {}, query: {})
    method, path = OPERATIONS.fetch(operation)
    raise ArgumentError if path.include?("{id}") && !id.to_s.match?(/\A[\w-]+\z/)

    uri = @uri + path.sub("{id}", id.to_s)
    uri.query = URI.encode_www_form(query) unless query.empty?
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 3, read_timeout: 20) do |http|
      http.send_request(method, uri.request_uri, body && JSON.generate(body), { "Api-Key" => @key, "Content-Type" => "application/json" }.merge(headers))
    end
  end
end
