# frozen_string_literal: true

RSpec.describe("Gateway") do
  it "routes API traffic through CORS and keeps the mirror limited to synthetic liveness" do
    gateway = YAML.safe_load_file("ops/gateway/routes.yaml").fetch("http")
    expect(gateway["routers"].fetch("api")["middlewares"]).to(include("cors"))
    expect(gateway["routers"].fetch("records")["middlewares"]).to(include("records-limit"))
    mirror = YAML.safe_load_file("ops/mirror.test.yaml").fetch("http")
    expect(mirror["routers"]["mirror"]["rule"]).to(eq("Path(`/health/live`) && Method(`GET`)"))
    expect(mirror["services"]["paired"]["mirroring"]["mirrorBody"]).to(be(false))
  end
end
