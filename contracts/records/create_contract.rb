# frozen_string_literal: true

module Records
  class CreateContract < Dry::Validation::Contract
    ID = /\A[a-zA-Z0-9_-]{1,128}\z/

    json do
      required(:external_id).filled(:string, format?: ID)
      required(:payload).value(:hash)
    end
  end
end
