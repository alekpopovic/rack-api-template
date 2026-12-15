#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "../config/boot"
require "aws-sdk-s3"

bucket = ENV.fetch("S3_BUCKET")
client = Aws::S3::Client.new(force_path_style: ENV.key?("AWS_ENDPOINT_URL_S3"))
data = SecureRandom.hex(16)
key = RackApi::Integrations::Resources.new("demo").upload(data, client: client, bucket: bucket)
begin
  abort "Round trip failed" unless client.get_object(bucket: bucket, key: key).body.read == data

  puts "Storage round trip passed"
ensure
  client.delete_object(bucket: bucket, key: key)
end
