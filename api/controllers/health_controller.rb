# frozen_string_literal: true

class HealthController < ApplicationController
  skip_before_action :check_api_key!

  def live
    render(json: { status: "ok", app: request.get_header("rack_api.settings").app_name })
  end

  def ready
    checks = { redis: redis_status }
    settings = request.get_header("rack_api.settings")
    if settings.records_enabled || settings.outbox_enabled || settings.retention_days.positive?
      postgres = RackApi::Database.available?
      response.set_header("X-Postgres-Status", postgres ? "ok" : "unavailable")
    end
    healthy = checks.values.all?("ok") && postgres != false
    render(json: { status: healthy ? "ok" : "unavailable", checks: checks }, status: healthy ? 200 : 503)
  end

  private

  def redis_status
    Sidekiq.redis { |redis| redis.call("PING") }
    "ok"
  rescue RedisClient::Error, ConnectionPool::TimeoutError
    "unavailable"
  end
end
