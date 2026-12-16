# frozen_string_literal: true

module V2
  class RecordsController < V1::RecordsController
    before_action { response.set_header("X-API-Version", "2") }
  end
end
