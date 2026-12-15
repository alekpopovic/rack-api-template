# frozen_string_literal: true

module V1
  class RealtimeController < ApplicationController
    def show
      key = request.get_header("rack_api.settings").realtime_key
      return not_found unless key
      raise RackApi::Errors::ValidationError, { query: ["unexpected parameters"] } unless request.query_parameters.empty?

      subject = request.get_header("rack_api.subject") || request.get_header("rack_api.key").id
      channel = RackApi::Realtime.new(request.get_header("rack_api.client"), subject)
      response.set_header("Cache-Control", "no-store")
      render_success(channel.issue(key))
    end
  end
end
