# frozen_string_literal: true

module Records
  class Write < ApplicationService
    def initialize(repository)
      @repository = repository
    end

    FIELD_TYPES = { "string" => [String], "integer" => [Integer], "number" => [Numeric],
      "boolean" => [TrueClass, FalseClass] }.freeze

    def validate(input, partial: false)
      result = self.class::CONTRACT.new.call(input)
      raise RackApi::Errors::ValidationError, result.errors if result.failure?

      unless input.keys.sort == result.to_h.keys.map(&:to_s).sort
        raise RackApi::Errors::ValidationError, { body: ["unexpected fields"] }
      end

      contract = self.class::CONTRACT
      if contract.const_defined?(:FULL, false) && !contract::SCHEMA["properties"].empty?
        unless partial
          contract::SCHEMA.fetch("properties").each do |key, rule|
            input["payload"][key] = rule["default"] if rule.key?("default") && !input["payload"].key?(key)
          end
        end
        schema = partial ? contract::PATCH : contract::FULL
        unless schema.valid?(input.fetch("payload"))
          raise RackApi::Errors::ValidationError, { payload: ["invalid fields or types"] }
        end
      end
      validate_fields(input.fetch("payload"), contract::FIELDS, partial) if contract.const_defined?(:FIELDS)

      # PostgreSQL JSONB cannot store a NUL character.
      if contains_null?(input)
        raise RackApi::Errors::ValidationError, { payload: ["contains unsupported characters"] }
      end
    end

    private

    def validate_fields(payload, fields, partial)
      return if fields.empty?

      valid = (payload.keys - fields.keys).empty? && fields.all? do |name, type|
        (partial && !payload.key?(name)) || FIELD_TYPES.fetch(type).any? { |klass| payload[name].is_a?(klass) }
      end
      raise RackApi::Errors::ValidationError, { payload: ["invalid fields or types"] } unless valid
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
