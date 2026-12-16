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
        Protocols::Schema.execute(query, context: { repository: repo }).to_h
      end
      render(json: result)
    end
  end
end
