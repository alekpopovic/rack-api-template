# frozen_string_literal: true

require "time"
require "json"
require "fileutils"
require "securerandom"

class IncidentHistory
  def initialize(root)
    @root = root
    FileUtils.mkdir_p(root, mode: 0o700)
  end

  def record(state, now, revision, metrics)
    raise ArgumentError unless revision.match?(/\A(?:unknown|[a-f0-9]{7,64})\z/)

    path = "#{@root}/active.json"
    File.open("#{@root}/lock", "w") do |lock|
      lock.flock(File::LOCK_EX)
      issue = JSON.parse(File.read(path)) if File.exist?(path)
      severity = { "Unavailable" => "P1", "Degraded" => "P2" }[state]
      return unless severity || issue

      issue ||= { "id" => SecureRandom.uuid, "opened" => now, "timeline" => [] }
      events = issue.fetch("timeline")
      if events.last&.fetch("state") != state
        events << { "time" => now, "state" => state, "revision" => revision, "severity" => severity, "metrics" => metrics }
      end
      File.write("#{path}.tmp", JSON.pretty_generate(issue), perm: 0o600)
      File.rename("#{path}.tmp", path)
      return unless state == "Operational"

      base = "#{@root}/#{issue.fetch("id")}"
      rows = events.map { |row| "- #{row["time"]} #{row["state"]} #{row["severity"]} #{row["revision"]}" }
      File.write("#{base}.md", ["# Incident #{issue["id"]}", *rows, "## Impact", "## Cause", "## Follow-up"].join("\n\n"))
      File.rename(path, "#{base}.json")
    end
  end
end
