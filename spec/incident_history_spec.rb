# frozen_string_literal: true

require "tmpdir"
require_relative "../ops/incident_history"

RSpec.describe(IncidentHistory) do
  it "coalesces repeated alerts and closes on verified recovery" do
    Dir.mktmpdir do |root|
      tracker = described_class.new(root)
      %w[Maintenance Degraded Degraded Unavailable Unknown Operational].each do |state|
        tracker.record(state, Time.now.utc.iso8601, "abcdef1", {})
      end
      timeline = JSON.parse(File.read(Dir["#{root}/*.json"].fetch(0))).fetch("timeline")
      expect(timeline.map { |row| row.fetch("state") }).to(eq(%w[Degraded Unavailable Unknown Operational]))
      expect(Dir["#{root}/*.md"].length).to(eq(1))
    end
  end
end
