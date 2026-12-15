# frozen_string_literal: true

class Outbox
  def initialize(db)
    @db = db
    @events = db[:outbox_events]
  end

  def replay(id)
    @events.where(id: id, state: ["failed", "delivered"]).update(state: "pending",
      attempts: 0, available_at: Time.now, finished_at: nil) == 1
  end

  def dispatch(webhook = nil)
    event = claim
    return false unless event

    begin
      webhook ||= RackApi.settings.subscriptions.webhook(event[:destination], event[:payload]["tenant_id"])
      webhook.deliver(event[:id], event[:payload])
    rescue RackApi::CircuitBreaker::Open
      finish(event, "pending", delay: 30, deferred: true)
      return false
    rescue ArgumentError
      finish(event, "failed")
    rescue StandardError => error
      state = event[:attempts] >= 8 ? "failed" : "pending"
      delay = error.is_a?(RackApi::Integrations::Webhook::RetryLater) ? error.delay : ApplicationJob.retry_delay(event[:attempts])
      finish(event, state, delay: delay)
    else
      finish(event, "delivered")
    end
    true
  end

  private

  def claim
    @db.transaction do
      now = Time.now
      event = @events.where(state: "pending").where { available_at <= now }.order(:available_at)
        .for_update.skip_locked.first
      if event
        @events.where(id: event[:id]).update(available_at: now + 60)
        @events.first(id: event[:id])
      end
    end
  end

  def finish(event, state, delay: 0, deferred: false)
    @db.transaction do
      scope = @events.where(event.slice(:id, :available_at, :state))
      updated = scope.update(state: state, attempts: event[:attempts] + (deferred ? 0 : 1),
        available_at: Time.now + delay, finished_at: state == "pending" ? nil : Time.now)
      if updated == 1
        @db[:delivery_attempts].insert(event_id: event[:id], outcome: deferred ? "deferred" : state)
      end
    end
  end
end
