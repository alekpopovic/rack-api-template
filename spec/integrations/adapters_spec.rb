# frozen_string_literal: true

if ENV["BUNDLE_WITH"].to_s.include?("integrations")
  require "jwt"
  require "faraday"
  require "flipper"
  require "aws-sdk-s3"

  RSpec.describe(RackApi::Integrations) do
    it "checks issuer, audience, permission and tenant" do
      key = OpenSSL::PKey::RSA.generate(2048)
      identity = RackApi::Integrations::Identity.new(key: key.public_key.to_pem, issuer: "issuer", audience: "api")
      claims = { iss: "issuer", aud: "api", sub: "user", tenant_id: "a", exp: Time.now.to_i + 60, scope: "records:read" }
      bearer = "Bearer #{JWT.encode(claims, key, "RS256")}"
      authorize = ->(auth, tenant) { identity.authorize!(auth, :show?, { tenant_id: tenant }, policy: RecordPolicy) }
      expect(authorize.call(bearer, "a")["sub"]).to(eq("user"))
      expect { authorize.call(bearer, "b") }.to(raise_error(RackApi::Errors::RequestError, "Forbidden"))
      expect { authorize.call("Bearer invalid", "a") }.to(raise_error(RackApi::Errors::RequestError, "Invalid access token"))
    end

    it "signs webhook deliveries and classifies errors" do
      client = double("HTTP")
      allow(Faraday).to(receive(:new).and_return(client))
      secret = "s" * 32
      hook = RackApi::Integrations::Webhook.new(url: "https://example.com/events", secret: secret)
      responses = [200, 403, 503]
      allow(client).to(receive(:post)) do |_, body, headers|
        expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{headers["X-Timestamp"]}.#{body}")
        expect(headers["X-Signature"]).to(eq(expected))
        status = responses.shift
        double(status: status, success?: status == 200, headers: {})
      end
      hook.deliver("id", {})
      expect { hook.deliver("id", {}) }.to(raise_error(ArgumentError))
      expect { hook.deliver("id", {}) }.to(raise_error(RuntimeError))
    end

    it "scopes storage, flags and cache to the tenant and composes email locally" do
      resources = RackApi::Integrations::Resources.new("shop")
      s3 = Aws::S3::Client.new(stub_responses: true, region: "eu-west-1")
      expect(resources.upload("content", bucket: "sample-bucket", client: s3)).to(start_with("shop/"))
      expect(resources.enabled?(:new_feature)).to(be(false))
      redis = double("Redis")
      allow(Sidekiq).to(receive(:redis).and_yield(redis))
      allow(redis).to(receive(:call).and_return(nil, "OK", 1, JSON.generate(expires: Time.now.to_f + 60, data: 42)))
      expect(resources.cache("item") { 42 }).to(eq(42))
      expect(resources.cache("item") { raise "cache miss" }).to(eq(42))
      allow(ENV).to(receive(:fetch).and_call_original)
      allow(ENV).to(receive(:fetch).with("MAIL_FROM").and_return("from@example.com"))
      allow(ENV).to(receive(:fetch).with("SMTP_HOST").and_return("localhost"))
      message = resources.email(to: "user@example.com", subject: "test", body: "example")
      expect(message.subject).to(eq("test"))
    end
  end
end
