# frozen_string_literal: true

module Idempotency
  extend ActiveSupport::Concern

  included do
    around_action :deduplicate, if: -> { request.post? && request.get_header("rack_api.client") }
  end

  # Keep the reservation on uncertain failures. Never release another owner's lock.
  RELEASE = <<~LUA
    if redis.call('GET',KEYS[1]) == ARGV[1] then return redis.call('DEL',KEYS[1]) end
    return 0
  LUA

  COMPLETE = <<~LUA
    if redis.call('GET',KEYS[1]) == ARGV[1] then
      redis.call('SET',KEYS[1],ARGV[2],'EX',ARGV[3])
      return 1
    end
    return 0
  LUA

  private

  def deduplicate
    token = request.headers["Idempotency-Key"]
    settings = request.get_header("rack_api.settings")
    return yield if token.nil? || settings.idempotency_ttl.zero?

    unless token.match?(/\A[a-zA-Z0-9._:-]{1,128}\z/)
      raise RackApi::Errors::RequestError.new("Invalid idempotency key", status: 400, code: "BAD_REQUEST_ERROR")
    end
    scope = [request.get_header("rack_api.client"), request.authorization, request.path, token]
    key = "#{settings.app_name}:idem:#{Digest::SHA256.hexdigest(JSON.generate(scope))}"
    input = [request.query_string, request.request_parameters]
    input << request.headers["If-Match"] if request.headers["If-Match"]
    fingerprint = Digest::SHA256.hexdigest(JSON.generate(input))
    owner = SecureRandom.uuid
    store = RackApi::Middleware::Traffic
    ttl = settings.idempotency_ttl
    previous = store.redis("SET", key, owner, "EX", ttl, "NX", "GET")
    return replay(previous, fingerprint) if previous

    begin
      yield
    rescue RackApi::Errors::ValidationError
      store.redis("EVAL", RELEASE, 1, key, owner)
      raise
    end
    return unless response.successful? && response.media_type == "application/json"

    result = JSON.generate([fingerprint, response.status, JSON.parse(response.body), response.get_header("ETag")])
    store.redis("EVAL", COMPLETE, 1, key, owner, result, ttl)
  end

  def replay(previous, fingerprint)
    if previous.start_with?("[")
      digest, status, body, etag = JSON.parse(previous)
      if digest == fingerprint
        response.set_header("Idempotency-Replayed", "true")
        response.set_header("ETag", etag) if etag
        body["meta"]["request_id"] = request.request_id if body.is_a?(Hash) && body["meta"].is_a?(Hash)
        return render(json: body, status: status)
      end
    end
    raise RackApi::Errors::RequestError.new("Idempotency key in use", status: 409, code: "IDEMPOTENCY_CONFLICT")
  end
end
