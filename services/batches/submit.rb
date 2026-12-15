# frozen_string_literal: true

module Batches
  class Submit < ApplicationService
    def initialize(repository)
      @repository = repository
    end

    def call(input)
      result = SubmitBatchContract.new.call(input)
      raise RackApi::Errors::ValidationError, result.errors if result.failure?

      @repository.enqueue(result[:external_ids].uniq.sort, **result.to_h.except(:external_ids))
    end
  end
end
