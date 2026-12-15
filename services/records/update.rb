# frozen_string_literal: true

module Records
  class Update < Write
    CONTRACT = UpdateContract

    def call(input, id:, version:, partial: false)
      validate(input, partial: partial)
      @repository.change(id, version, "updated") do |row|
        payload = input.fetch("payload")
        previous = row.fetch(:payload)
        payload = previous.merge(payload) if partial && previous.respond_to?(:merge)
        { payload: Sequel.pg_jsonb(payload) }
      end
    end
  end
end
