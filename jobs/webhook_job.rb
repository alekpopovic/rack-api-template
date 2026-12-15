# frozen_string_literal: true

class WebhookJob < ApplicationJob
  sidekiq_options queue: "low", retry: 8

  def perform(event_id, payload)
    once(event_id) { RackApi::Integrations::Webhook.new.deliver(event_id, payload) }
  end
end
