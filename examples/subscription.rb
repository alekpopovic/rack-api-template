#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "../clients/client"
require "securerandom"

headers = File.readlines("tmp/platform/headers", chomp: true).to_h { |line| line.split(": ", 2) }
api = RackApiClient.new("http://127.0.0.1:3000", headers.fetch("Api-Key"))
id = "trial-#{SecureRandom.hex(8)}"
created = api.call("post_api_v1_records", headers: headers,
  body: { external_id: id, payload: { plan: "trial", seats: 3 } })
abort "Create failed" unless created.code == "201"

version = created.fetch("ETag")
begin
  changed = api.call("patch_api_v1_records_id", id: id, headers: headers.merge("If-Match" => version),
    body: { payload: { plan: "pro" } })
  abort "Plan change failed" unless changed.code == "200"

  version = changed.fetch("ETag")
  result = api.call("get_api_v1_records_id", id: id, headers: headers.merge("Prefer" => "consistency=strong"))
  abort "Unexpected subscription" unless JSON.parse(result.body).dig("data", "payload") == { "plan" => "pro", "seats" => 3 }

  puts "Subscription upgraded with seats preserved"
ensure
  removed = api.call("delete_api_v1_records_id", id: id, headers: headers.merge("If-Match" => version))
  if removed.code == "204"
    api.call("delete_api_v1_records_id_purge", id: id, headers: headers.merge("If-Match" => removed.fetch("ETag")))
  end
end
