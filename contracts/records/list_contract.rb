# frozen_string_literal: true

module Records
  class ListContract < Dry::Validation::Contract
    params do
      config.validate_keys = true
      optional(:cursor).filled(:integer, gt?: 0, lteq?: 2_147_483_647)
      optional(:limit).filled(:integer, gt?: 0, lteq?: 100)
      optional(:sort).filled(:string, included_in?: ["asc", "desc"])
      optional(:external_id).filled(:string, format?: CreateContract::ID)
      optional(:q).filled(:string, max_size?: 100)
    end
  end
end
