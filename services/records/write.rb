# frozen_string_literal: true

module Records
  class Write < ApplicationService
    def initialize(repository)
      @repository = repository
    end

    private

    def validate(input)
      result = self.class::CONTRACT.new.call(input)
      raise RackApi::Errors::ValidationError, result.errors.to_h if result.failure?

      unless input.keys.sort == result.to_h.keys.map(&:to_s).sort
        raise RackApi::Errors::ValidationError, { body: ["unexpected fields"] }
      end

      # PostgreSQL JSONB cannot store a NUL character.
      if contains_null?(input)
        raise RackApi::Errors::ValidationError, { payload: ["contains unsupported characters"] }
      end
    end

    def contains_null?(value)
      case value
      when Hash
        value.any? { |key, child| contains_null?(key) || contains_null?(child) }
      when Array
        value.any? { |child| contains_null?(child) }
      when String
        value.include?("\0")
      end
    end
  end
end
