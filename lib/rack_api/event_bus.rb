# frozen_string_literal: true

module RackApi
  class EventBus
    def initialize(db, group:, schemas:, jetstream: nil)
      raise ArgumentError unless group.match?(/\A[\w-]{1,64}\z/)

      @db = db
      @group = group
      @schemas = schemas
      @js = jetstream
      @stream = "#{RackApi.settings.app_name}.events"
      @worker = SecureRandom.hex(8)
    end

    def publish(type, tenant, data, version: 1, id: SecureRandom.uuid)
      event = { "id" => id, "type" => type, "tenant" => tenant, "version" => version, "data" => data }
      validate(event)
      if @js
        @js.publish(@stream, JSON.generate(event))
      else
        redis("XADD", @stream, "*", "event", JSON.generate(event))
      end
      id
    end

    def lag
      return @js.consumer_info(@js.find_stream_name_by_subject(@stream), @group).num_pending if @js

      redis("XINFO", "GROUPS", @stream).map { |g| hash(g) }.find { |g| g["name"] == @group }
    end

    def replay(id)
      row = @db[:event_failures].first(consumer: @group, event_id: id)
      event = row.fetch(:event)
      publish(event["type"], event["tenant"], event["data"], version: event["version"], id: id)
    end

    def poll(&handler)
      if @js
        @subscription ||= @js.pull_subscribe(@stream, @group)
        @subscription.fetch(10, no_wait: true).each do |message|
          deliver(JSON.parse(message.data), &handler)
          message.ack
        end
      else
        entries.each do |id, fields|
          deliver(JSON.parse(hash(fields).fetch("event")), &handler)
          redis("XACK", @stream, @group, id)
        end
      end
    end

    def deliver(event)
      validate(event)
      key = { consumer: @group, event_id: event.fetch("id") }
      begin
        @db.transaction do
          inserted = @db[:event_inbox].insert_conflict.returning.insert(key).first
          yield(event, @db) if inserted
          @db[:event_failures].where(key).delete
        end
      rescue StandardError => error
        values = { event: Sequel.pg_jsonb(event), reason: error.class.name }
        @db[:event_failures].insert_conflict(target: key.keys, update: values).insert(key.merge(values))
      end
    end

    private

    def validate(event)
      validator = @schemas[[event["type"], event["version"]]]
      unless event["id"].is_a?(String) && event["id"].match?(/\A[\w-]{1,128}\z/) &&
          event["tenant"].is_a?(String) && event["tenant"].match?(/\A[\w-]{1,64}\z/) &&
          event["data"].is_a?(Hash) && validator&.call(event["data"])
        raise ArgumentError, "Unknown event or invalid payload"
      end
    end

    def entries
      begin
        redis("XGROUP", "CREATE", @stream, @group, "0", "MKSTREAM")
      rescue RedisClient::CommandError => error
        raise unless error.message.include?("BUSYGROUP")
      end
      claimed = redis("XAUTOCLAIM", @stream, @group, @worker, 60_000, "0-0", "COUNT", 10)[1]
      return claimed unless claimed.empty?

      result = redis("XREADGROUP", "GROUP", @group, @worker, "COUNT", 10, "STREAMS", @stream, ">")
      result ? result.to_h.fetch(@stream) : []
    end

    def hash(value)
      value.is_a?(Hash) ? value : Hash[*value]
    end

    def redis(*args)
      Sidekiq.redis { |connection| connection.call(*args) }
    end
  end
end
