# frozen_string_literal: true

class SubmitBatchContract < Dry::Validation::Contract
  json do
    config.validate_keys = true
    required(:external_ids).value(:array, min_size?: 1, max_size?: 5000)
  end

  rule(:external_ids) do
    unless value.all? { |id| id.is_a?(String) && Records::CreateContract::ID.match?(id) }
      key.failure("must contain valid external IDs")
    end
  end
end
