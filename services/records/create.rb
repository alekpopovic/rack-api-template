# frozen_string_literal: true

module Records
  class Create < Write
    CONTRACT = CreateContract

    def call(input)
      validate(input)
      @repository.create(input.fetch("external_id"), input.fetch("payload"))
    end
  end
end
