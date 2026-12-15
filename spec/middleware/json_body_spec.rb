# frozen_string_literal: true

RSpec.describe(RackApi::Middleware::JsonBody, :http) do
  let(:settings) { settings_for("MAX_REQUEST_BYTES" => "10") }

  it "measures bytes and accepts exactly the configured maximum" do
    authorize_api
    header "Content-Type", "application/json"
    payload = JSON.generate(x: "é")
    expect(payload.bytesize).to(eq(10))
    post "/examples/validate", payload
    expect(last_response.status).to(eq(422))
    post "/examples/validate", payload + " "
    expect(last_response.status).to(eq(413))
  end

  it "keeps downstream JSON failures separate from client parse errors" do
    allow(Examples::Validate).to(receive(:call).and_raise(JSON::ParserError, "downstream"))
    authorize_api
    header "Content-Type", "application/json"
    post "/api/v1/examples/validate", "{}"
    expect(last_response.status).to(eq(500))
    expect(last_response.body).not_to(include("downstream"))
  end
end
