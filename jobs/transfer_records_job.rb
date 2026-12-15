# frozen_string_literal: true

class TransferRecordsJob < ApplicationJob
  MAX_BYTES = 5_000_000

  def perform(tenant, action, key)
    require "aws-sdk-s3"
    require "csv"
    raise ArgumentError unless %w[import export].include?(action) && tenant.match?(/\A[\w-]{1,64}\z/) &&
      key.match?(/\A#{Regexp.escape(tenant)}\/[a-f0-9-]{36}\.(csv|json)\z/)

    settings = RackApi.settings
    raise ArgumentError if settings.dedicated_tenant && tenant != settings.dedicated_tenant

    storage = Aws::S3::Client.new(force_path_style: ENV.key?("AWS_ENDPOINT_URL_S3"))
    object = { bucket: ENV.fetch("S3_BUCKET"), key: key }
    once("#{action}:#{key}", lease: 600) do
      RackApi::Database.resource(settings, tenant, read: false) do |db|
        repo = RecordRepository.new(db, tenant: tenant, settings: settings, publish: settings.outbox_enabled)
        if action == "import"
          body = storage.get_object(**object, range: "bytes=0-#{MAX_BYTES}").body.read
          import(repo, body, key.end_with?(".csv"))
        else
          body = export(repo, key.end_with?(".csv"))
          settings.plans[tenant]&.charge(settings.app_name, bytes: body.bytesize)
          storage.put_object(**object, body: body)
        end
      end
    end
  rescue JSON::ParserError, CSV::MalformedCSVError, RackApi::Errors::ValidationError
    raise ArgumentError, "Invalid transfer file", cause: nil
  end

  def import(repo, body, csv)
    raise ArgumentError if body.bytesize > MAX_BYTES

    items = if csv
      CSV.parse(body, headers: true).map do |row|
        { "external_id" => row.fetch("external_id"), "payload" => JSON.parse(row.fetch("payload")) }
      end
    else
      JSON.parse(body)
    end
    raise ArgumentError unless items.is_a?(Array) && items.size.between?(1, 1000) && items.all?(Hash)

    service = Records::Create.new(repo)
    items.each { |item| service.validate(item) }
    repo.transaction { items.each_slice(100) { |batch| repo.bulk(batch, update: false) } }
  end

  def export(repo, csv)
    rows = repo.list(limit: 1000)
    raise ArgumentError, "Export exceeds 1000 rows" if rows.length > 1000

    body = if csv
      CSV.generate do |out|
        out << %w[external_id payload]
        rows.each { |row| out << [row[:external_id], JSON.generate(row[:payload])] }
      end
    else
      JSON.generate(rows.map { |row| row.slice(:external_id, :payload) })
    end
    raise ArgumentError if body.bytesize > MAX_BYTES

    body
  end
end
