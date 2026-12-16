# frozen_string_literal: true

RSpec.describe("OpenAPI routes") do
  it "documents every application method and path exactly once" do
    allow_any_instance_of(RackApi::Modules).to(receive(:files).with("routes.rb").and_return(Dir["modules/*/routes.rb"].sort))
    routes = RackApi::Router.build.routes.filter_map do |route|
      next if route.defaults[:action] == "not_found"

      path = route.path.spec.to_s.delete_suffix("(.:format)").gsub(/:(\w+)/, '{\1}')
      [route.verb.downcase, path]
    end
    paths = YAML.safe_load_file("docs/openapi.yaml").fetch("paths")
    documented = paths.flat_map do |path, entry|
      (entry.keys & %w[get post patch put delete options head]).map { |method| [method, path] }
    end
    expect(routes).to(match_array(documented))
  end
end
