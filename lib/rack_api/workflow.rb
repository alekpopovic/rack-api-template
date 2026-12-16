# frozen_string_literal: true

require "yaml"

module RackApi
  class Workflow
    attr_reader :version

    def initialize(yaml)
      raise ArgumentError if yaml.bytesize > 262_144

      @document = YAML.safe_load(yaml)
      @version = @document.fetch("version")
      @nodes = @document.fetch("nodes")
      raise ArgumentError unless version.is_a?(Integer) && version.positive? && @nodes.is_a?(Hash) && @nodes.size.between?(1, 100)

      @nodes.each do |id, node|
        raise ArgumentError unless id.is_a?(String) && id.match?(/\A\w{1,64}\z/) && node.is_a?(Hash)
        raise ArgumentError unless SubmitBatchContract.new.call("external_ids" => node.fetch("items")).success?
        raise ArgumentError unless %w[completed failed always].include?(node.fetch("on", "completed"))
        raise ArgumentError unless node.fetch("after", []).is_a?(Array)
      end
      pending = @nodes.dup
      until pending.empty?
        before = pending.size
        pending.delete_if do |_, node|
          ids = node.fetch("after", [])
          raise ArgumentError unless (ids - @nodes.keys).empty?

          (ids & pending.keys).empty?
        end
        raise ArgumentError if before == pending.size
      end
    end

    def settled?(states)
      return false unless states.values.all? { |state| %w[completed failed cancelled].include?(state) }

      skipped = []
      loop do
        blocked = (@nodes.keys - states.keys - skipped).select do |id|
          node = @nodes.fetch(id)
          expected = node.fetch("on", "completed")
          node.fetch("after", []).any? do |parent|
            skipped.include?(parent) || (states.key?(parent) && expected != "always" && expected != states[parent])
          end
        end
        break if blocked.empty?

        skipped.concat(blocked)
      end
      (@nodes.keys - states.keys - skipped).empty?
    end

    def export
      YAML.dump(@document)
    end

    def ready(states:, events: [], approvals: [])
      @nodes.keys.select do |id|
        node = @nodes.fetch(id)
        next false if states.key?(id) || (node["approval"] && !approvals.include?(id))
        next false if node["event"] && !events.include?(node["event"])

        node.fetch("after", []).all? do |parent|
          expected = node.fetch("on", "completed")
          state = states[parent]
          (expected == "always" && %w[completed failed cancelled].include?(state)) || expected == state
        end
      end
    end

    def dispatch(repository, **input)
      ready(**input).to_h do |id|
        [id, repository.enqueue(@nodes.fetch(id).fetch("items")).fetch(:id)]
      end
    end
  end
end
