# frozen_string_literal: true

module Records
  class Update < Write
    CONTRACT = UpdateContract

    def call(input, id:, version:, partial: false)
      validate(input, partial: partial)
      @repository.change(id, version, "updated") do |row|
        payload = input.fetch("payload")
        payload = row[:payload].merge(payload) if partial && row[:payload].respond_to?(:merge)
        { payload: Sequel.pg_jsonb(payload) }
      end
    end
  end
end
