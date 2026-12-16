# frozen_string_literal: true

require_relative "schema"

module V1
  class GraphController < ApplicationController
    def create
      query = request.request_parameters["query"]
      raise RackApi::Errors::ValidationError, { query: ["invalid"] } unless query.is_a?(String) && query.bytesize.between?(1, 8192)

      tenant = request.env.fetch("rack_api.client")
      settings = request.env.fetch("rack_api.settings")
      result = RackApi::Database.resource(settings, tenant, read: true) do |db|
        repo = RecordRepository.new(db, tenant: tenant, settings: settings)
        access = request.env.fetch("rack_api.key")
        scopes = request.env["rack_api.scopes"]
        context = { repository: repo }
        if settings.realtime_key && access.allowed?("realtime:read") && (!scopes || scopes.include?("realtime:read"))
          subject = request.env["rack_api.subject"] || access.id
          context[:notification_token] = -> { RackApi::Realtime.new(tenant, subject).issue(settings.realtime_key).fetch(:token) }
        end
        response.set_header("Cache-Control", "no-store")
        Protocols::Schema.execute(query, context: context).to_h
      end
      render(json: result)
    end
  end
end
