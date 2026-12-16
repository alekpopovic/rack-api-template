# frozen_string_literal: true

require_relative "../modules/portal/boot"

RSpec.describe("Developer portal", :http) do
  before do
    allow_any_instance_of(RackApi::Modules).to(receive(:files).with("routes.rb").and_return(["modules/portal/routes.rb"]))
  end

  it "requires an API key and a subject and validates commands" do
    get "/api/v1/portal"
    expect(last_response.status).to(eq(401))
    authorize_api
    get "/api/v1/portal"
    expect(last_response.status).to(eq(403))
    post "/api/v1/portal", JSON.generate(action: "unknown"), "CONTENT_TYPE" => "application/json"
    expect(last_response.status).to(eq(422))
  end
end
