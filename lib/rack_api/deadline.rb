# frozen_string_literal: true

module RackApi
  module Deadline
    class << self
      def remaining(env)
        seconds = env.fetch("rack_api.deadline") - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        return seconds if seconds.positive?

        raise Errors::RequestError.new("Request timed out", status: 504, code: "DEADLINE_EXCEEDED")
      end
    end
  end
end
