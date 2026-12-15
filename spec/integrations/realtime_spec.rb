# frozen_string_literal: true

if ENV["BUNDLE_WITH"].to_s.include?("integrations")
  RSpec.describe(RackApi::Realtime, :http) do
    let(:key) { SecureRandom.hex(32) }
    let(:settings) { settings_for("REALTIME_ENABLED" => "true", "CENTRIFUGO_CLIENT_TOKEN_HMAC_SECRET_KEY" => key) }

    it "binds subscriptions to the authenticated tenant and key" do
      get "/api/v1/realtime"
      expect(last_response.status).to(eq(401))
      authorize_api
      get "/api/v1/realtime?tenant=other"
      expect(last_response.status).to(eq(422))
      get "/api/v1/realtime"
      expect(last_response.status).to(eq(200))
      claims = JWT.decode(json_body.dig("data", "token"), key, true, algorithm: "HS256").first
      expect(claims["channels"].last).to(eq("personal:#{claims['sub']}"))
      expect(claims["channels"].first).to(start_with("tenant:"))
    end
  end
end
