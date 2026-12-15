# frozen_string_literal: true

module Management
  class Execute < ApplicationService
    class Contract < Dry::Validation::Contract
      json do
        config.validate_keys = true
        required(:action).filled(:string, included_in?: %w[suspend issue rotate revoke cancel retry replay flag invalidate])
        optional(:id).filled(:string, format?: /\A[\w-]{1,128}\z/)
        optional(:tenant).filled(:string, format?: /\A[\w-]{1,64}\z/)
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
        return keys.issue(values.fetch(:tenant), values.fetch(:role)) if action == "issue"

        keys.change(values.fetch(:id), rotate: action == "rotate")
      when "suspend"
        raise ArgumentError unless @settings.managed_keys

        { revoked: @db[:managed_keys].where(tenant_id: values.fetch(:tenant), revoked_at: nil).update(revoked_at: Time.now) }
      when "flag"
        enabled = values.fetch(:enabled) == "true"
        @db[:feature_flags].insert_conflict(target: :name, update: { enabled: enabled }).insert(name: values.fetch(:id), enabled: enabled)
        { enabled: enabled }
      when "cancel", "retry"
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
