# frozen_string_literal: true

module ExampleSerializer
  class << self
    def call(record)
      record.slice(:email, :valid)
    end
  end
end
