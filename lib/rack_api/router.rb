# frozen_string_literal: true

module RackApi
  module Router
    class << self
      def build(settings = RackApi.settings)
        path = File.join(ROOT, "config/routes.rb")
        ActionDispatch::Routing::RouteSet.new.tap do |router|
          router.draw do
            @examples_enabled = settings.examples_enabled
            instance_eval(File.read(path), path)
          end
        end
      end
    end
  end
end
