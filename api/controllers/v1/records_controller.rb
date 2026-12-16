# frozen_string_literal: true

module V1
  class RecordsController < ApplicationController
    FACETS_ENABLED = false
    REPOSITORY = RecordRepository
    POLICY = ResourcePolicy
    SERIALIZER = RecordSerializer
    SERVICES = ::Records

    around_action :with_repository

    def index
      query = Records::ListContract.new.call(request.query_parameters)
      raise RackApi::Errors::ValidationError, query.errors.to_h if query.failure?

      options = { limit: 25 }.merge(query.to_h)
      if options[:facet] && !self.class::FACETS_ENABLED
        raise RackApi::Errors::ValidationError, { facet: ["requires API v2"] }
      end
      fields = options.delete(:fields)&.split(",")&.map(&:to_sym)
      relation = options.delete(:include)
      scope = "#{self.class::REPOSITORY::RELATIONS[relation]}:read"
      scopes = request.get_header("rack_api.scopes")
      if relation && (!request.get_header("rack_api.key").allowed?(scope) || (scopes && !scopes.include?(scope)))
        raise RackApi::Errors::RequestError.new("Forbidden", status: 403, code: "FORBIDDEN")
      end
      rows = @repository.list(**options)
      if rows.size > options[:limit]
        rows.pop
        cursor = rows.last[:id]
      end
      related = @repository.related(rows, relation) if relation
      data = rows.map do |row|
        item = serialize(row)
        item = item.slice(*fields) if fields
        if related
          target = related[row[:payload][relation]]
          item[:included] = target && RecordSerializer.call(target)
        end
        item
      end
      pagination = { limit: options[:limit], next_cursor: cursor }
      pagination[:facets] = @repository.facets if options[:facet]
      render_collection(data, pagination: pagination)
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

    def bulk_upsert
      service = self.class::SERVICES::Create.new(@repository)
      items = batch_items
      items.each { |item| service.validate(item) }
      rows = @repository.transaction do
        items.map { |item| serialize(@repository.create(item["external_id"], item["payload"], upsert: true)) }
      end
      render_success(rows)
    end

    def bulk_delete
      items = batch_items
      service = self.class::SERVICES::Delete.new(@repository)
      rows = @repository.transaction do
        items.map do |item|
          unless item.keys.sort == %w[external_id lock_version] && item["external_id"].is_a?(String) &&
              Records::CreateContract::ID.match?(item["external_id"]) && item["lock_version"].is_a?(Integer) && item["lock_version"].positive?
            raise RackApi::Errors::ValidationError, { items: ["require external_id and lock_version"] }
          end
          serialize(service.call(id: item["external_id"], version: item["lock_version"]))
        end
      end
      render_success(rows)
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

      tenant = self.class::POLICY.tenant(request)
      strong = request.headers["Prefer"].to_s.split(",").map(&:strip).include?("consistency=strong")
      RackApi::Database.resource(settings, tenant, read: !strong && (request.get? || request.head?)) do |db|
        @repository = self.class::REPOSITORY.new(db, tenant: tenant, publish: settings.outbox_enabled, settings: settings)
        begin
          yield
        rescue StandardError => error
          raise unless defined?(Sequel::ForeignKeyConstraintViolation) && error.is_a?(Sequel::ForeignKeyConstraintViolation)

          raise RackApi::Errors::ValidationError, { payload: ["invalid or referenced resource"] }
        end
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

    def batch_items
      input = request.request_parameters
      items = input["items"]
      unless input.keys == ["items"] && items.is_a?(Array) && items.size.between?(1, 100) && items.all?(Hash)
        raise RackApi::Errors::ValidationError, { items: ["must contain 1 to 100 objects"] }
      end
      items
    end

    def bulk(update:)
      items = batch_items
      items.each { |item| yield(item) }
      rows = @repository.bulk(items, update: update).map { |row| serialize(row) }
      render_success(rows)
    end

    def serialize(row)
      self.class::SERIALIZER.call(row)
    end

    def respond_record(row, status = :ok)
      response.set_header("ETag", %("#{row[:lock_version]}"))
      if status == :ok && (request.get? || request.head?)
        tags = request.headers["If-None-Match"].to_s.split(",").map { |tag| tag.strip.delete_prefix("W/") }
        return head(:not_modified) if tags.include?("*") || tags.include?(response.get_header("ETag"))
      end
      render_success(serialize(row), status: status)
    end
  end
end
