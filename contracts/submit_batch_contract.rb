# frozen_string_literal: true

class SubmitBatchContract < Dry::Validation::Contract
  json do
    config.validate_keys = true
    optional(:parents).value(:array, min_size?: 1, max_size?: 20).each(:string)
    optional(:on_parent).filled(:string, included_in?: %w[completed failed always])
    optional(:priority).value(:integer, gteq?: 0, lteq?: 9)
    optional(:run_at).filled(:string, max_size?: 40)
    optional(:depends_on).filled(:string, format?: /\A[a-f0-9-]{36}\z/)
    required(:external_ids).value(:array, min_size?: 1, max_size?: 5000)
  end

  rule(:parents) do
    next unless key?

    key.failure("invalid dependencies") unless value.all? { |id| id.match?(/\A[a-f0-9-]{36}\z/) } && !values[:depends_on]
  end

  rule(:run_at) do
    next unless key?

    begin
      Time.iso8601(value)
      key.failure("must include a time zone") unless value.match?(/(Z|[+-]\d\d:\d\d)\z/)
    rescue ArgumentError
      key.failure("must be an ISO 8601 timestamp")
    end
  end

  rule(:external_ids) do
    unless value.all? { |id| id.is_a?(String) && Records::CreateContract::ID.match?(id) }
      key.failure("must contain valid external IDs")
    end
  end
end
