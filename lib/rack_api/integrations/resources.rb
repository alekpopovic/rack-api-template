# frozen_string_literal: true

module RackApi
  module Integrations
    class Resources
      def initialize(tenant)
        raise ArgumentError, "Invalid tenant" unless tenant.is_a?(String) && tenant.match?(/\A[\w-]{1,64}\z/)

        @tenant = tenant
      end

      def cache(key, ttl: 60, version: 1, stale: 30, &block)
        ttl = Runtime.new(@tenant).current.fetch("cache_ttl", ttl) if defined?(Runtime) && Modules.new.enabled.include?("runtime")
        Cache.new(@tenant, key, version: version).fetch(ttl: ttl, stale: stale, &block)
      end

      def invalidate(key, version: 1)
        Cache.new(@tenant, key, version: version).invalidate
      end

      def enabled?(feature, segments: [])
        flags = RackApi.settings.plan(@tenant)&.flags
        return flags[feature.to_s] if flags&.key?(feature.to_s)
        if defined?(Runtime) && Modules.new.enabled.include?("runtime")
          variant = Runtime.new(@tenant).variant(feature, @tenant, segments: segments)
          return variant == "B" if variant
        end

        if RackApi.settings.database_enabled?
          override = Database.with_connection { |db| db[:feature_flags].where(name: feature.to_s).get(:enabled) }
          return override unless override.nil?
        end
        require "flipper"
        Flipper.enabled?(feature, Flipper::Actor.new("tenant:#{@tenant}"))
      end

      def upload(io, client: nil, bucket: ENV.fetch("S3_BUCKET"))
        require "aws-sdk-s3"
        RackApi.settings.plan(@tenant)&.charge(RackApi.settings.app_name, bytes: io.size)
        key = "#{@tenant}/#{SecureRandom.uuid}"
        (client || Aws::S3::Client.new(force_path_style: ENV.key?("AWS_ENDPOINT_URL_S3"))).put_object(bucket: bucket, key: key, body: io)
        key
      end

      def email(to:, subject:, body:)
        require "mail"
        message = Mail.new(from: ENV.fetch("MAIL_FROM"), to: to, subject: subject, body: body)
        local = RackApi.settings.environment == "development" && ENV["SMTP_HOST"] == "mailpit"
        message.delivery_method(:smtp, address: ENV.fetch("SMTP_HOST"), port: Integer(ENV.fetch("SMTP_PORT", "587")),
          user_name: ENV["SMTP_USERNAME"], password: ENV["SMTP_PASSWORD"], enable_starttls: !local, enable_starttls_auto: false,
          openssl_verify_mode: "peer", open_timeout: 3, read_timeout: 10)
        message
      end
    end
  end
end
