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
