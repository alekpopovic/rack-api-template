# frozen_string_literal: true

require_relative "schema"

repo = Object.new
def repo.list(**filters)
  raise unless filters == { limit: 2, in: "a,b" }

  [{ external_id: "b" }]
end
result = Protocols::Schema.execute('{ a:record(id:"a") b:record(id:"b") }', context: { repository: repo })
raise result.to_h.inspect unless result["data"] == { "a" => nil, "b" => "b" }
raise unless Protocols::Schema.execute("{" + (1..60).map { |i| "r#{i}:record(id:\"x\")" }.join(" ") + "}")["errors"]
operation = "subscription { notifications }"
raise unless Protocols::Schema.execute(operation)["errors"]
response = Protocols::Schema.execute(operation, context: { notification_token: -> { "fixture" } })
raise response.to_h.inspect unless response.dig("data", "notifications") == "fixture"
