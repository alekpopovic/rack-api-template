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
