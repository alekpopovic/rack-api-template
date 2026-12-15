# frozen_string_literal: true

require "tmpdir"
require "open3"
require "fileutils"

RSpec.describe("Resource generator") do
  it "creates a bootable resource, checks its contract and refuses collisions" do
    Dir.mktmpdir("rack-resource") do |dir|
      %w[bin config api contracts services jobs repositories lib docs db].each do |name|
        FileUtils.cp_r(File.join(RackApi::ROOT, name), dir)
      end
      FileUtils.mkdir_p("#{dir}/spec")
      FileUtils.cp("spec/spec_helper.rb", "#{dir}/spec")
      env = { "RACK_ENV" => "test", "COVERAGE" => nil, "BUNDLE_GEMFILE" => File.join(RackApi::ROOT, "Gemfile") }
      name = "sample#{SecureRandom.hex(4)}_products"
      generate = [RbConfig.ruby, "bin/generate", "resource", name]
      _, error, status = Open3.capture3(env, *generate, chdir: dir)
      expect(status.success?).to(be(true), error)
      output, status = Open3.capture2e(env, RbConfig.ruby, Gem.bin_path("rspec-core", "rspec"),
        "-r", "./spec/spec_helper", "spec", chdir: dir)
      expect(status.success?).to(be(true), output)
      expect(output).to(include("3 examples, 0 failures"))
      expect(YAML.safe_load_file("#{dir}/docs/openapi.yaml")["paths"]).to(have_key("/api/v1/#{name}/{id}"))
      _, _, status = Open3.capture3(env, *generate, chdir: dir)
      expect(status.success?).to(be(false))
    end
  end
end
