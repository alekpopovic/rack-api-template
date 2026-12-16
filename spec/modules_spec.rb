# frozen_string_literal: true

require "tmpdir"
require "fileutils"

RSpec.describe(RackApi::Modules) do
  it "detects transitive conflicts before changing the enabled set" do
    registry = described_class.new
    expect(registry.plan(["jobs", "database"])).to(eq(["database", "jobs"]))
    registry.catalog["database"]["conflicts"] = ["admin"]
    expect { registry.plan(["admin", "jobs"]) }.to(raise_error(ArgumentError, /conflicts/))
    registry.catalog["jobs"]["settings"]["RECORDS_ENABLED"] = "false"
    expect { registry.plan(["jobs"]) }.to(raise_error(ArgumentError, /RECORDS_ENABLED/))
  end

  it "rejects incompatible and cyclic dependencies" do
    registry = described_class.new
    registry.catalog["billing"]["versions"] = { "database" => ">= 2" }
    expect { registry.resolve("billing") }.to(raise_error(ArgumentError))
    registry.catalog["database"]["version"] = "2"
    expect(registry.resolve("billing")).to(eq(["database", "billing"]))
    registry.catalog["database"]["requires"] = ["billing"]
    expect { registry.resolve("billing") }.to(raise_error(ArgumentError))
  end

  it "installs dependencies, preserves settings and protects active dependencies" do
    Dir.mktmpdir do |root|
      FileUtils.cp_r("modules", root)
      Dir.mkdir("#{root}/config")
      registry = described_class.new(root)
      registry.catalog.each_key { |name| expect(registry.resolve(name)).to(include(name)) }
      registry.change("jobs", install: true)
      expect(described_class.new(root).environment({})).to(include("JOBS_ENABLED" => "true", "RECORDS_ENABLED" => "true"))
      expect(registry.missing({})).to(eq(["DATABASE_URL"]))
      expect { registry.change("database", install: false) }.to(raise_error(ArgumentError))
      registry.change("jobs", install: false)
      expect(registry.enabled).to(eq(["database"]))
    end
  end
end

RSpec.describe("Dedicated schemas") do
  it "requires a tenant and limits schema identifiers" do
    expect { settings_for("DEDICATED_SCHEMA" => "tenant_demo") }.to(raise_error(ArgumentError))
    expect { settings_for("DEDICATED_TENANT" => "demo", "DEDICATED_SCHEMA" => "public") }.to(raise_error(ArgumentError))
    expect(settings_for("DEDICATED_TENANT" => "demo", "DEDICATED_SCHEMA" => "tenant_demo").dedicated_schema).to(eq("tenant_demo"))
  end
end
