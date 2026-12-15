# frozen_string_literal: true

class HelloJob < ApplicationJob
  sidekiq_options retry: 3

  def perform
    once(jid) { logger.info(event: "hello_job", message: "Hello world") }
  end
end
