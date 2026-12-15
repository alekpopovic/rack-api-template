#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "../clients/client"
require "securerandom"

headers = File.readlines("tmp/platform/headers", chomp: true).to_h { |line| line.split(": ", 2) }
api = RackApiClient.new("http://127.0.0.1:3000", headers.fetch("Api-Key"))
id = "sku-#{SecureRandom.hex(6)}"
created = api.call("post_api_v1_records", headers: headers.merge("Idempotency-Key" => id),
  body: { external_id: id, payload: { name: "Notebook", stock: 8 } })
abort "Create failed with HTTP #{created.code}" unless created.code == "201"

begin
  version = created.fetch("ETag")
  updated = api.call("patch_api_v1_records_id", id: id, headers: headers.merge("If-Match" => version),
    body: { payload: { stock: 7 } })
  abort "Update failed with HTTP #{updated.code}" unless updated.code == "200"

  version = updated.fetch("ETag")
  puts JSON.parse(updated.body).dig("data", "payload")
ensure
  deleted = api.call("delete_api_v1_records_id", id: id, headers: headers.merge("If-Match" => version))
  if deleted.code == "204"
    api.call("delete_api_v1_records_id_purge", id: id, headers: headers.merge("If-Match" => deleted.fetch("ETag")))
  end
end
