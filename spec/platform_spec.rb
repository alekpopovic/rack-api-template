# frozen_string_literal: true

RSpec.describe("Platform profile", :http) do
  let(:settings) do
    settings_for("CLIENT_NETWORKS" => '{"default":["192.0.2.0/24"]}', "HTTP_COMPRESSION" => "true")
  end

  it "keeps health live during maintenance and limits concurrent requests" do
    allow(settings).to(receive(:maintenance).and_return(true))
    get "/health/live"
    expect(last_response.status).to(eq(200))
    get "/api/v1/examples"
    expect(last_response.status).to(eq(503))
    allow(settings).to(receive(:maintenance).and_return(false))
    allow(settings).to(receive(:max_inflight).and_return(1))
    traffic = RackApi::Middleware::Traffic.new(->(env) { traffic.call(env) })
    expect { traffic.call("rack_api.settings" => settings) }.to(raise_error(RackApi::Errors::RequestError, /temporarily/))
  end

  it "denies other networks before accepting requests from the configured address range" do
    authorize_api
    header "Origin", "https://client.example"
    header "X-Forwarded-For", "192.0.2.1"
    get "/api/v1/examples"
    expect(last_response.status).to(eq(403))
    expect(json_body["request_id"]).to(eq(last_response["x-request-id"]))
    expect(last_response["access-control-allow-origin"]).to(eq("https://client.example"))
    header "Accept-Encoding", "gzip"
    get "/api/v1/examples", {}, "REMOTE_ADDR" => "192.0.2.1"
    expect(last_response.status).to(eq(200))
    expect(last_response["Content-Encoding"]).to(eq("gzip"))
    expect(settings.allowed_ip?("default", nil)).to(be(false))
  end

  it "rejects malformed networks, missing admin credentials and incompatible grants" do
    expect { settings_for("CLIENT_NETWORKS" => '{"shop":["invalid"]}') }.to(raise_error(ArgumentError))
    expect { settings_for("ADMIN_ENABLED" => "true").validate_http! }.to(raise_error(ArgumentError))
    expect { settings_for("OAUTH_CLIENT_CREDENTIALS" => "true").validate_http! }.to(raise_error(ArgumentError))
    get "/admin"
    expect(last_response.status).to(eq(404))
  end

  it "keeps immutable cache entries isolated and returns a copy on each hit" do
    allow(RackApi.settings).to(receive(:local_cache).and_return(1))
    allow(RackApi::Cache).to(receive(:redis).and_return(nil, "OK", 1))
    cache = RackApi::Cache.new("demo", "row", version: [4, 2])
    cache.fetch(ttl: 60) { { name: "old" } }
    cache.fetch(ttl: 60) { raise "unexpected miss" }["name"] = "new"
    expect(cache.fetch(ttl: 60) { raise "unexpected miss" }).to(eq("name" => "old"))
    cache.invalidate
  end
end

RSpec.describe("Reader selection", :http) do
  it "routes strong reads to the writer" do
    allow(settings).to(receive(:records_enabled).and_return(true))
    expect(RackApi::Database).to(receive(:resource).with(settings, "default", read: false).and_raise(RackApi::Errors::RequestError.new("unavailable", status: 503, code: "STORE_UNAVAILABLE")))
    authorize_api
    header "Prefer", "consistency=strong"
    get "/api/v1/records"
    expect(last_response.status).to(eq(503))
  end
end
