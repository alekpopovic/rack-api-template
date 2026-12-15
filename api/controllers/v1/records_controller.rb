# frozen_string_literal: true

module V1
  class RecordsController < ApplicationController
    REPOSITORY = RecordRepository
    POLICY = ResourcePolicy
    SERIALIZER = RecordSerializer
    SERVICES = ::Records

    around_action :with_repository

    def index
      query = Records::ListContract.new.call(request.query_parameters)
      raise RackApi::Errors::ValidationError, query.errors.to_h if query.failure?

      options = { limit: 25 }.merge(query.to_h)
      rows = @repository.list(**options)
      if rows.size > options[:limit]
        rows.pop
        cursor = rows.last[:id]
      end
      render_collection(rows.map { |row| serialize(row) }, pagination: { limit: options[:limit], next_cursor: cursor })
    end

    def show
      row = @repository.find(external_id)
      return not_found unless row

      respond_record(row)
    end

    def create
      respond_record(self.class::SERVICES::Create.new(@repository).call(request.request_parameters), :created)
    end

    def update
      row = self.class::SERVICES::Update.new(@repository).call(request.request_parameters,
        id: external_id, version: version, partial: request.patch?)
      respond_record(row)
    end

    def destroy
      row = self.class::SERVICES::Delete.new(@repository).call(id: external_id, version: version)
      response.set_header("ETag", %("#{row[:lock_version]}"))
      head(:no_content)
    end

    def restore
      respond_record(@repository.recover(external_id, version, purge: false))
    end

    def purge
      @repository.recover(external_id, version, purge: true)
      head(:no_content)
    end

    def bulk_create
      service = self.class::SERVICES::Create.new(@repository)
      bulk(update: false) { |item| service.validate(item) }
    end

    def bulk_update
      service = self.class::SERVICES::Update.new(@repository)
      bulk(update: true) do |item|
        id = item["external_id"]
        lock = item["lock_version"]
        unless id.is_a?(String) && Records::CreateContract::ID.match?(id) && lock.is_a?(Integer) && lock.positive?
          raise RackApi::Errors::ValidationError, { items: ["require external_id and lock_version"] }
        end
        service.validate(item.except("external_id", "lock_version"))
      end
    end

    private

    def with_repository
      settings = request.get_header("rack_api.settings")
      return not_found unless settings.records_enabled

      RackApi::Database.with_connection do |db|
        @repository = self.class::REPOSITORY.new(db, tenant: self.class::POLICY.tenant(request), publish: settings.outbox_enabled, settings: settings)
        yield
      end
    end

    def external_id
      id = request.path_parameters[:id]
      raise RackApi::Errors::ValidationError, { external_id: ["invalid"] } unless Records::CreateContract::ID.match?(id)

      id
    end

    def version
      value = request.headers["If-Match"]
      unless value&.match?(/\A"[1-9]\d{0,9}"\z/)
        raise RackApi::Errors::RequestError.new("Supply a quoted version in If-Match", status: 428, code: "VERSION_REQUIRED")
      end
      value.delete('"').to_i
    end

    def bulk(update:)
      input = request.request_parameters
      items = input["items"]
      unless input.keys == ["items"] && items.is_a?(Array) && items.size.between?(1, 100) && items.all?(Hash)
        raise RackApi::Errors::ValidationError, { items: ["must contain 1 to 100 objects"] }
      end
      items.each { |item| yield(item) }
      rows = @repository.bulk(items, update: update).map { |row| serialize(row) }
      render_success(rows)
    end

    def serialize(row)
      self.class::SERIALIZER.call(row)
    end

    def respond_record(row, status = :ok)
      response.set_header("ETag", %("#{row[:lock_version]}"))
      render_success(serialize(row), status: status)
    end
  end
end
