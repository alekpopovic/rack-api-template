# frozen_string_literal: true

module RackApi
  module Router
    class << self
      def build
        path = File.join(ROOT, "config/routes.rb")
        ActionDispatch::Routing::RouteSet.new.tap do |router|
          router.draw { instance_eval(File.read(path), path) }
        end
      end
    end
  end
end
