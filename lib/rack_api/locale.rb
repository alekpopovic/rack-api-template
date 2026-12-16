# frozen_string_literal: true

module RackApi
  module Locale
    SR = JSON.parse(File.read(File.join(ROOT, "config/sr.json"))).freeze

    class << self
      def text(message, language)
        language == "sr" ? SR.fetch(message, message) : message
      end

      def errors(env, errors)
        languages = Rack::Request.new(env).accept_language
        selected = languages.filter_map do |name, weight|
          code = name.downcase.split("-").first
          code if weight.positive? && %w[en sr].include?(code)
        end.first
        return errors unless selected == "sr"

        errors.map do |error|
          message = error[:message]
          translated = text(message, selected)
          translated = "Neispravna vrednost" if error[:code] == "VALIDATION_ERROR" && translated == message
          error.merge(message: translated)
        end
      end
  end
  end
end
