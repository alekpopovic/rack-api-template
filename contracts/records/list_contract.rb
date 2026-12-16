# frozen_string_literal: true

module Records
  class ListContract < Dry::Validation::Contract
    params do
      config.validate_keys = true
      optional(:cursor).filled(:integer, gt?: 0, lteq?: 2_147_483_647)
      optional(:limit).filled(:integer, gt?: 0, lteq?: 100)
      optional(:sort).filled(:string, included_in?: ["asc", "desc"])
      optional(:external_id).filled(:string, format?: CreateContract::ID)
      optional(:gt).filled(:integer, gteq?: 0, lteq?: 2_147_483_647)
      optional(:lt).filled(:integer, gt?: 0, lteq?: 2_147_483_647)
      optional(:in).filled(:string, max_size?: 2000, format?: /\A[\w-]+(?:,[\w-]+){0,49}\z/)
      optional(:fields).filled(:string, format?: /\A(?:external_id|payload|lock_version|created_at|updated_at|deleted_at)(?:,(?:external_id|payload|lock_version|created_at|updated_at|deleted_at)){0,5}\z/)
      optional(:include).filled(:string, format?: /\A[a-z][a-z0-9_]{0,39}_id\z/)
      optional(:facet).filled(:string, included_in?: %w[status category])
      optional(:status).filled(:string, max_size?: 64)
      optional(:category).filled(:string, max_size?: 64)
      optional(:search).filled(:string, max_size?: 100)
      optional(:q).filled(:string, max_size?: 100)
    end
  end
end
