# frozen_string_literal: true

require "json_schemer"

RSpec.describe("Versioned API", :http) do
  let(:settings) { settings_for("DOCS_ENABLED" => "true") }
  let(:document) { YAML.safe_load_file(File.join(RackApi::ROOT, "docs/openapi.yaml")) }
  let(:contract) { JSONSchemer.openapi(document) }

  def expect_schema(code)
    expect(last_response.status).to(eq(code))
    path = last_request.path.gsub("/", "~1")
    method = last_request.request_method.downcase
    schema = contract.ref("#/paths/#{path}/#{method}/responses/#{code}/content/application~1json/schema")
    expect(schema.valid?(json_body)).to(be(true))
  end

  it "publishes a valid spec with working routes and cache validators" do
    get "/openapi.json"
    expect(json_body).to(eq(document))
    expect(contract.validate.to_a).to(be_empty)
    get "/openapi.json", {}, "HTTP_IF_NONE_MATCH" => last_response["etag"]
    expect(last_response.status).to(eq(304))
    get "/docs"
    expect(last_response.body).to(include("SwaggerUIBundle"))
    get "/docs/console"
    expect(last_response.body).to(include("GraphQL playground"))
    get "/docs/console.js"
    expect(last_response.content_type).to(eq("text/javascript"))
  end

  it "does not publish docs by default in test or production" do
    expect(settings_for("RACK_ENV" => "production").docs_enabled).to(be(false))
    get "/docs"
    expect(last_response.status).to(eq(200))
    response = Rack::MockRequest.new(RackApi::Application.build(settings: settings_for, logger: logger)).get("/docs")
    expect(response.status).to(eq(404))
  end

  it "matches the health and legacy schemas" do
    authorize_api
    %w[/health /health/live /examples].each do |path|
      get path
      expect_schema(200)
    end
    allow(Sidekiq).to(receive(:redis).and_raise(RedisClient::CannotConnectError))
    get "/health/ready"
    expect_schema(503)
  end

  it "returns request metadata with bounded pagination" do
    authorize_api
    get "/api/v1/examples"
    expect_schema(200)
    expect(json_body["meta"]).to(include("total" => 1, "page" => 1, "request_id" => last_response["x-request-id"]))
    get "/api/v1/examples?page=2&per_page=1"
    expect(json_body["data"]).to(eq([]))
    %w[page=0 per_page=101 page=-1 page[]=1 page=abc].each do |query|
      get "/api/v1/examples?#{query}"
      expect(last_response.status).to(eq(422))
      expect(contract.schema("Failure").valid?(json_body)).to(be(true))
    end
  end

  it "conforms to both validation schemas and logs the client" do
    authorize_api
    header "Content-Type", "application/json; charset=UTF-8"
    %w[/examples/validate /api/v1/examples/validate].each do |path|
      post path, JSON.generate(email: "user@example.com", password: "never-return")
      expect_schema(200)
      expect(last_response.body + log_output.string).not_to(include("never-return"))
    end
    expect(log_output.string).to(include('"event":"audit"', '"client":"default"'))
  end

  it "includes CORS headers and request IDs on errors" do
    header "Origin", "https://client.example"
    header "Content-Type", "application/json"
    [[401, "{}"], [400, "{"], [413, "x" * (settings.max_request_bytes + 1)], [422, "{}"]].each do |code, body|
      authorize_api if code == 422
      post "/api/v1/examples/validate", body
      expect(last_response.status).to(eq(code))
      expect(last_response["access-control-allow-origin"]).to(eq("https://client.example"))
      expect(json_body["request_id"]).to(eq(last_response["x-request-id"]))
      expect(contract.schema("Failure").valid?(json_body)).to(be(true))
    end
  end

  it "isolates concurrent request IDs" do
    client = Rack::MockRequest.new(app)
    threads = 12.times.map do |n|
      Thread.new do
        result = client.get("/api/v1/examples", "HTTP_X_REQUEST_ID" => "test-#{n}", "HTTP_API_KEY" => settings.api_key)
        JSON.parse(result.body).dig("meta", "request_id")
      end
    end
    expect(threads.map(&:value)).to(eq(12.times.map { |n| "test-#{n}" }))
  end
end
