# frozen_string_literal: true

require_relative "boot"
require "sidekiq-scheduler"

Sidekiq.configure_server do |config|
  config.concurrency = RackApi.settings.sidekiq_concurrency
  config[:timeout] = RackApi.settings.sidekiq_timeout
  config.redis = RackApi.settings.redis_options
  config.logger = RackApi.logger
  config.client_middleware { |chain| chain.add(RackApi::Instrumentation::Jobs::Client) }
  config.server_middleware { |chain| chain.add(RackApi::Instrumentation::Jobs::Server) }
  config.error_handlers << lambda do |error, context, _config|
    RackApi::Telemetry.report(error, context.dig(:job, "request_id"))
  end
  config.death_handlers << lambda do |job, error|
    RackApi.logger.error(event: "job_dead", jid: job["jid"], request_id: job["request_id"], error_class: error.class.name)
  end
  schedule = config[:scheduler]&.fetch(:schedule, {})
  schedule&.delete(:dispatch_outbox) unless RackApi.settings.outbox_enabled
  schedule&.delete(:cleanup) if RackApi.settings.retention_days.zero?
  schedule&.delete(:maintain_operations) unless RackApi.settings.database_enabled?
  schedule&.delete(:process_batches) unless RackApi.settings.jobs_enabled
  if RackApi.settings.example_jobs_enabled?
    entry = config[:scheduler]&.dig(:schedule, :hello_world)
    entry[:cron] = RackApi.settings.hello_cron if entry
  else
    config[:scheduler]&.fetch(:schedule, {})&.delete(:hello_world)
  end
end
