# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "rack-api-template"
  spec.version = "2.0.0"
  spec.metadata["template_sha"] = IO.popen(["git", "rev-parse", "HEAD"], &:read).strip
  spec.summary = "Generate a Rack API application with optional workers and PostgreSQL"
  spec.authors = ["Rack API template contributors"]
  spec.homepage = "https://github.com/alekpopovic/rack-api-template"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0"
  spec.bindir = "cli"
  spec.executables = ["rack-api-template"]
  spec.files = IO.popen(["git", "ls-files", "-z"], &:read).split("\0").reject do |name|
    name.start_with?(".github/", ".agents/", ".codex/", ".kamal/", "cli/") || name == "AGENTS.md"
  end + ["cli/rack-api-template"]
end
