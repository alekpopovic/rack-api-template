# frozen_string_literal: true

module V1
  class JobsController < ApplicationController
    around_action :with_repository

    def create
      render_success(Batches::Submit.new(@repository).call(request.request_parameters), status: :accepted)
    end

    def show
      render_success(@repository.show(request.path_parameters[:id]))
    end

    def events
      id = request.path_parameters[:id]
      initial = @repository.show(id, schedule: true)
      response.headers["Content-Type"] = "text/event-stream"
      response.headers["Cache-Control"] = "no-store"
      response.headers["X-Accel-Buffering"] = "no"
      self.response_body = Enumerator.new do |stream|
        10.times do |n|
          data = n.zero? ? initial : @repository.show(id, schedule: true)
          stream << "event: progress\ndata: #{JSON.generate(data)}\n\n"
          break unless BatchRepository::ACTIVE.include?(data[:state])
          break if n == 9

          sleep(1)
        end
      end
    end

    def cancel
      render_success(@repository.transition(request.path_parameters[:id], :cancel))
    end

    def retry_job
      render_success(@repository.transition(request.path_parameters[:id], :retry))
    end

    private

    def with_repository
      return not_found unless request.get_header("rack_api.settings").jobs_enabled

      RackApi::Database.with_connection do |db|
        @repository = BatchRepository.new(db, tenant: request.get_header("rack_api.client"))
        yield
      end
    end
  end
end
