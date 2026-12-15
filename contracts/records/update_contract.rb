# frozen_string_literal: true

module Records
  class UpdateContract < Dry::Validation::Contract
    json do
      required(:payload).value(:hash)
    end
  end
end
