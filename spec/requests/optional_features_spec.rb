# frozen_string_literal: true

RSpec.describe("Optional API features", :http) do
  let(:settings) do
    settings_for("V1_DEPRECATION" => "2027-01-01T00:00:00Z", "V1_SUNSET" => "2028-01-01T00:00:00Z")
  end

  it "keeps records disabled by default and announces the v1 lifecycle" do
    authorize_api
    expect(RackApi::Database).not_to(receive(:pool))
    get "/api/v1/records"
    expect(last_response.status).to(eq(404))
    get "/api/v1/examples"
    expect(last_response["Deprecation"]).to(eq("@1798761600"))
    expect(last_response["Sunset"]).to(eq("Sat, 01 Jan 2028 00:00:00 GMT"))
    get "/examples"
    expect(last_response["Sunset"]).to(be_nil)
  end

  it "supports browser preflight for versioned updates" do
    header "Origin", "https://client.example"
    header "Access-Control-Request-Headers", "Api-Key,If-Match,Content-Type"
    header "Access-Control-Request-Method", "PATCH"
    options "/api/v1/records/example"
    expect(last_response["Access-Control-Allow-Methods"]).to(include("PATCH", "PUT", "DELETE"))
  end
end

RSpec.describe("Starter configuration", :http) do
  let(:settings) { settings_for("EXAMPLES_ENABLED" => "false", "DOCS_ENABLED" => "true", "APP_NAME" => "billing") }

  it "removes example routes from the running router and public documentation" do
    authorize_api
    get "/examples"
    expect(last_response.status).to(eq(404))
    get "/openapi.json"
    expect(json_body["paths"]).not_to(have_key("/api/v1/examples"))
    expect(json_body["info"]["title"]).to(eq("billing"))
  end
end

RSpec.describe("JWT documentation", :http) do
  let(:settings) do
    settings_for("DOCS_ENABLED" => "true", "JWT_ENABLED" => "true",
      "OIDC_ISSUER" => "https://issuer.example", "OIDC_AUDIENCE" => "billing")
  end

  it "requires both credentials and leaves probes public" do
    get "/openapi.json"
    expect(json_body["security"]).to(eq([{ "ApiKey" => [], "Bearer" => [] }]))
    expect(json_body.dig("components", "securitySchemes", "Bearer", "scheme")).to(eq("bearer"))
    expect(json_body.dig("paths", "/health/live", "get", "security")).to(eq([]))
  end
end
