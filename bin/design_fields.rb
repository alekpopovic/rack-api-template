# frozen_string_literal: true

module DesignFields
  def self.constraints(source, depth = 0)
    abort "Invalid constraints" unless depth <= 7 && source.is_a?(Hash)
    result = source.slice("minimum", "maximum", "minLength", "maxLength", "minItems", "maxItems")
    abort "Invalid bounds" unless result.values.all? { |x| x.is_a?(Numeric) && x.abs <= 1_000_000_000 }
    if depth.positive?
      abort "Invalid nested type" unless %w[object array string integer number boolean].include?(source["type"])
      result["type"] = source["type"]
    end
    if source["properties"]
      result["properties"] = source["properties"].transform_values { |v| constraints(v, depth + 1) }
      result["required"] = source["required"] if source["required"].is_a?(Array)
    end
    result["items"] = constraints(source["items"], depth + 1) if source["items"]
    result
  end

  def self.sample(schema, fallback, budget = [512])
    abort "Sample too complex" if (budget[0] -= 1).negative?
    case schema["type"]
    when "object" then schema.fetch("properties", {}).transform_values { |value| sample(value, nil, budget) }
    when "array"
      count = schema.fetch("minItems", 0)
      abort "Sample array too large" unless (0..10).cover?(count)
      Array.new(count) { sample(schema.fetch("items", { "type" => "string" }), nil, budget) }
    when "integer", "number" then schema.fetch("minimum", [fallback || 1, schema.fetch("maximum", 1)].min)
    when "boolean" then true
    else
      size = schema.fetch("minLength", 0)
      abort "Sample string too large" unless (0..4096).cover?(size)
      (fallback || "sample").ljust(size, "x")[0, schema.fetch("maxLength", 4096)]
    end
  end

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
    schema.merge!(constraints(field.fetch("rules", {})))
    example = sample(schema, example)
    if field.key?("default")
      require "json_schemer"
      example = field["default"]
      abort "Invalid default" unless JSONSchemer.schema(schema).valid?(example)
      schema["default"] = example
    end
    require "json_schemer"
    abort "Provide a valid field default for this constraint" unless JSONSchemer.schema(schema).valid?(example)
    [schema, example, field.fetch("required", true) && !field.key?("default")]
  end
end
