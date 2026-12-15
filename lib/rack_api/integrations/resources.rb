# frozen_string_literal: true

module RackApi
  module Integrations
    class Resources
      def initialize(tenant)
        raise ArgumentError, "Invalid tenant" unless tenant.is_a?(String) && tenant.match?(/\A[\w-]{1,64}\z/)

        @tenant = tenant
      end

      def cache(key, ttl: 60)
        name = "#{RackApi.settings.app_name}:cache:#{@tenant}:#{Digest::SHA256.hexdigest(key)}"
        cached = Sidekiq.redis { |redis| redis.call("GET", name) }
        return JSON.parse(cached) if cached

        raw = JSON.generate(yield)
        Sidekiq.redis { |redis| redis.call("SET", name, raw, "EX", ttl) }
        JSON.parse(raw)
      end

      def enabled?(feature)
        require "flipper"
        Flipper.enabled?(feature, Flipper::Actor.new("tenant:#{@tenant}"))
      end

      def upload(io, client: nil, bucket: ENV.fetch("S3_BUCKET"))
        require "aws-sdk-s3"
        key = "#{@tenant}/#{SecureRandom.uuid}"
        (client || Aws::S3::Client.new).put_object(bucket: bucket, key: key, body: io)
        key
      end

      def email(to:, subject:, body:)
        require "mail"
        message = Mail.new(from: ENV.fetch("MAIL_FROM"), to: to, subject: subject, body: body)
        message.delivery_method(:smtp, address: ENV.fetch("SMTP_HOST"), port: Integer(ENV.fetch("SMTP_PORT", "587")),
          user_name: ENV["SMTP_USERNAME"], password: ENV["SMTP_PASSWORD"], enable_starttls: true,
          openssl_verify_mode: "peer", open_timeout: 3, read_timeout: 10)
        message
      end
    end
  end
end
