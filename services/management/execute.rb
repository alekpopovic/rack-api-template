# frozen_string_literal: true

module Management
  class Execute < ApplicationService
    class Contract < Dry::Validation::Contract
      json do
        config.validate_keys = true
        required(:action).filled(:string, included_in?: %w[restore_file chain preview cancel_many retry_many limits schedule unschedule pause resume suspend issue rotate revoke cancel retry replay flag invalidate])
        optional(:ids).filled(:string, format?: /\A[a-f0-9-]{36}(?:,[a-f0-9-]{36}){0,19}\z/)
        optional(:condition).filled(:string, included_in?: %w[completed failed always])
        optional(:version).filled(:string, max_size?: 256)
        optional(:cron).filled(:string, max_size?: 100)
        optional(:slots).filled(:string, format?: /\A[1-9]\d?\z/)
        optional(:per_minute).filled(:string, format?: /\A[1-9]\d{0,4}\z/)
        optional(:id).filled(:string, format?: /\A[\w-]{1,128}\z/)
        optional(:tenant).filled(:string, format?: /\A[\w-]{1,64}\z/)
        optional(:scopes).filled(:string, max_size?: 1024)
        optional(:role).filled(:string, included_in?: RackApi::Access::ROLES.keys)
        optional(:enabled).filled(:string, included_in?: %w[true false])
      end
    end

    def initialize(db, settings)
      @db = db
      @settings = settings
    end

    def call(input)
      result = Contract.new.call(input)
      raise ArgumentError if result.failure? || !@settings.admin_write

      values = result.to_h
      action = values.fetch(:action)
      case action
      when "issue", "rotate", "revoke"
        raise ArgumentError unless @settings.managed_keys

        keys = RackApi::KeyStore.new(@db, @settings)
        return keys.issue(values.fetch(:tenant), values.fetch(:role), scopes: values.fetch(:scopes, "*")) if action == "issue"

        keys.change(values.fetch(:id), rotate: action == "rotate")
      when "suspend"
        raise ArgumentError unless @settings.managed_keys

        { revoked: @db[:managed_keys].where(tenant_id: values.fetch(:tenant), revoked_at: nil).update(revoked_at: Time.now) }
      when "flag"
        enabled = values.fetch(:enabled) == "true"
        @db[:feature_flags].insert_conflict(target: :name, update: { enabled: enabled }).insert(name: values.fetch(:id), enabled: enabled)
        { enabled: enabled }
      when "restore_file"
        raise ArgumentError unless @settings.storage

        RackApi::Files.new(values.fetch(:tenant)).restore(values.fetch(:id), values.fetch(:version))
      when "preview"
        require "fugit"
        cron = Fugit::Cron.parse(values.fetch(:cron))
        raise ArgumentError unless cron

        date = Time.now
        Array.new(5) { date = cron.next_time(date).to_t }
      when "chain", "cancel_many", "retry_many"
        repository = BatchRepository.new(@db, tenant: values.fetch(:tenant))
        ids = values.fetch(:ids).split(",").uniq.sort
        if action == "chain"
          return repository.enqueue([values.fetch(:id)], parents: ids, on_parent: values.fetch(:condition))
        end
        @db.transaction { ids.map { |id| repository.transition(id, action == "cancel_many" ? :cancel : :retry) } }
      when "limits"
        options = { slots: values.fetch(:slots).to_i, per_minute: values.fetch(:per_minute).to_i }
        @db[:batch_limits].insert_conflict(target: :tenant_id, update: options).insert(options.merge(tenant_id: values.fetch(:tenant)))
        options
      when "schedule", "unschedule"
        require "fugit"
        target = { tenant_id: values.fetch(:tenant), item: values.fetch(:id) }
        return { removed: @db[:batch_schedules].where(target).delete } if action == "unschedule"

        cron = Fugit::Cron.parse(values.fetch(:cron))
        raise ArgumentError unless cron

        options = { cron: values[:cron], due: cron.next_time.to_t }
        @db[:batch_schedules].insert_conflict(target: target.keys, update: options).insert(options.merge(target))
        options
      when "cancel", "retry", "pause", "resume"
        BatchRepository.new(@db, tenant: values.fetch(:tenant)).transition(values.fetch(:id), action.to_sym)
      when "replay"
        raise ArgumentError unless Outbox.new(@db).replay(values.fetch(:id))

        { queued: true }
      when "invalidate"
        { deleted: RackApi::Cache.new(values.fetch(:tenant), values.fetch(:id)).invalidate }
      end
    end
  end
end
