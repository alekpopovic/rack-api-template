# frozen_string_literal: true

require "erb"

module RackApi
  class Notifications
    def initialize(tenant, channels:, store: Sidekiq)
      @channels = channels
      @key = "#{RackApi.settings.app_name}:notifications:#{Digest::SHA256.hexdigest(tenant)}"
      @store = store
    end

    def preferences(user, channels)
      raise ArgumentError unless (channels - (@channels.keys + ["inbox"])).empty?

      call("HSET", "#{@key}:preferences", user, JSON.generate(channels))
    end

    def deliver(user, message, language: "en")
      message = Locale.text(message, language)
      raise ArgumentError unless message.is_a?(String) && message.bytesize.between?(1, 4096)

      enabled = JSON.parse(call("HGET", "#{@key}:preferences", user) || '["inbox"]')
      enabled.to_h do |channel|
        begin
          if channel == "inbox"
            name = inbox_key(user)
            call("LPUSH", name, message)
            call("LTRIM", name, 0, 99)
          else
            @channels.fetch(channel).call(user, message)
          end
          status = "sent"
        rescue StandardError
          status = "failed"
        end
        call("HINCRBY", "#{@key}:stats", "#{channel}:#{status}", 1)
        [channel, status]
      end
    end

    def inbox(user)
      call("LRANGE", inbox_key(user), 0, 99)
    end

    def stats
      call("HGETALL", "#{@key}:stats")
    end

    class << self
      def html(template, text)
        template.gsub("{{message}}") { ERB::Util.html_escape(text) }
      end

      def browser(subscription)
        require "open3"
        lambda do |user, text|
          data = JSON.generate(subscription: subscription.call(user), text: text)
          _, _, status = Open3.capture3("uv", "run", File.join(__dir__, "push.py"), stdin_data: data)
          raise IOError unless status.success?
        end
      end

      def provider(channel, client, path, recipient)
        lambda do |user, text|
          to = recipient.call(user)
          payload = case channel
          when "telegram" then { chat_id: to, text: text }
          when "discord" then { content: text, allowed_mentions: { parse: [] } }
          when "slack" then { channel: to, text: text, mrkdwn: false }
          when "teams" then { text: text }
          when "fcm" then { message: { token: to, notification: { body: text } } }
          when "sms" then { To: to, From: ENV.fetch("SMS_FROM"), Body: text }
          else raise ArgumentError
          end
          response = client.post(path, payload)
          raise IOError unless response.success?
          raise IOError if response.body.is_a?(Hash) && response.body["ok"] == false
        end
      end
    end

    private

    def inbox_key(user)
      "#{@key}:inbox:#{Digest::SHA256.hexdigest(user)}"
    end

    def call(*args)
      @store.redis { |redis| redis.call(*args) }
    end
  end

  class NotificationJob < ApplicationJob
    def perform(event_id)
      once(event_id) { Notifications.dispatcher.call(event_id) }
    end
  end

  class Notifications
    class << self
      attr_accessor :dispatcher
    end
  end
end
