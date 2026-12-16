# frozen_string_literal: true

module DesignFields
  def self.build(field, parents)
    type = field.fetch("type")
    schema, example = case type
    when "uuid" then [{ "type" => "string", "format" => "uuid" }, "00000000-0000-4000-8000-000000000001"]
    when "datetime" then [{ "type" => "string", "format" => "date-time" }, "2026-01-01T00:00:00Z"]
    when "date" then [{ "type" => "string", "format" => "date" }, "2026-01-01"]
    when "array" then [{ "type" => "array" }, []]
    when "json" then [{ "type" => "object" }, {}]
    when "enum"
      values = field.fetch("values")
      abort "Invalid enum" unless values.is_a?(Array) && values.any? && values.all? { |x| x.is_a?(String) && !x.empty? }
      [{ "type" => "string", "enum" => values.uniq }, values.first]
    when "integer" then [{ "type" => "integer" }, 1]
    when "decimal" then [{ "type" => "number" }, 1.5]
    when "boolean" then [{ "type" => "boolean" }, true]
    else
      abort "Invalid field type" unless type == "string" || parents.include?(type)
      [{ "type" => "string" }, "sample"]
    end
    if field.key?("default")
      require "json_schemer"
      example = field["default"]
      abort "Invalid default" unless JSONSchemer.schema(schema).valid?(example)
      schema["default"] = example
    end
    [schema, example, field.fetch("required", true) && !field.key?("default")]
  end
end
