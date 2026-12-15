# frozen_string_literal: true

class ResourcePolicy
  class << self
    def tenant(request)
      request.get_header("rack_api.client")
    end
  end
end
