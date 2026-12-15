# frozen_string_literal: true

module RackApi
  class Subscriptions
    def initialize(env)
      @targets = JSON.parse(env.fetch("WEBHOOK_SUBSCRIPTIONS", "{}"))
      raise ArgumentError unless @targets.is_a?(Hash)

      @targets.each do |name, target|
        raise ArgumentError unless name.match?(/\A[\w-]{1,64}\z/) && name != "default"
        raise ArgumentError unless target["tenant"].is_a?(String) && !target["tenant"].empty?
        raise ArgumentError unless target["events"].is_a?(Array) && target["events"].all?(String)

        raise ArgumentError unless [1, 2].include?(target.fetch("version", 1))

        url = URI.parse(target.fetch("url"))
        raise ArgumentError unless url.is_a?(URI::HTTPS) && url.host && !url.userinfo

        %w[secret previous_secret].each do |field|
          next if field == "previous_secret" && !target.key?(field)

          raise ArgumentError unless target[field].is_a?(String) && target[field].bytesize >= 32
        end
      end
    rescue StandardError
      raise ArgumentError, "Invalid WEBHOOK_SUBSCRIPTIONS", cause: nil
    end

    def empty?
      @targets.empty?
    end

    def matches(tenant, event)
      return ["default"] if empty?

      @targets.filter_map do |name, target|
        name if target["tenant"] == tenant && target["events"].include?(event)
      end
    end

    def version(destination)
      @targets.fetch(destination, {}).fetch("version", 1)
    end

    def webhook(destination, tenant)
      return Integrations::Webhook.new if destination == "default" && empty?

      target = @targets[destination]
      raise ArgumentError, "Inactive subscription" unless target && target["tenant"] == tenant

      Integrations::Webhook.new(url: target["url"], secret: target["secret"], previous_secret: target["previous_secret"])
    end
  end
end
