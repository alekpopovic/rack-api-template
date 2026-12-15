# frozen_string_literal: true

class DispatchOutboxJob < ApplicationJob
  sidekiq_options queue: "low", retry: 3

  def perform
    return unless RackApi.settings.outbox_enabled

    outbox = Outbox.new(RackApi::Database.pool)
    webhook = RackApi::Integrations::Webhook.new
    25.times { break unless outbox.dispatch(webhook) }
  end
end
