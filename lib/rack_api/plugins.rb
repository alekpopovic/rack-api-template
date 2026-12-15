# frozen_string_literal: true

module RackApi
  module Plugins
    HANDLERS = Concurrent::Map.new

    class << self
      def register(name, &handler)
        raise ArgumentError, "Duplicate or missing plugin" if !handler || HANDLERS.put_if_absent(name, handler)
      end

      def emit(event)
        HANDLERS.each_pair do |name, handler|
          handler.call(event.freeze)
        rescue StandardError => error
          RackApi.logger.warn(event: "plugin_failed", plugin: name, error_class: error.class.name)
        end
      end
    end
  end
end
