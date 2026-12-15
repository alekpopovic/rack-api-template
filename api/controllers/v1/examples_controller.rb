# frozen_string_literal: true

module V1
  class ExamplesController < ApplicationController
    def index
      page = positive_integer("page", 1, 1_000_000)
      size = positive_integer("per_page", 25, 100)
      rows = [{ message: "Hello" }]
      render_collection(rows.drop((page - 1) * size).take(size),
        pagination: { page: page, per_page: size, total: rows.size, total_pages: rows.size.fdiv(size).ceil })
    end

    def validate
      render_success(ExampleSerializer.call(Examples::Validate.call(request.request_parameters)))
    end

    private

    def positive_integer(name, default, limit)
      value = request.query_parameters.fetch(name, default.to_s)
      return value.to_i if value.is_a?(String) && value.match?(/\A[1-9]\d{0,6}\z/) && value.to_i <= limit

      raise RackApi::Errors::ValidationError.new({ name => ["must be between 1 and #{limit}"] })
    end
  end
end
