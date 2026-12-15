# frozen_string_literal: true

if ENV["BUNDLE_WITH"].to_s.include?("integrations")
  require "jwt"
  require "faraday"

  RSpec.describe(RackApi::Integrations::Identity) do
    it "refreshes issuer signing keys and checks both tenant and requested scope" do
      key = OpenSSL::PKey::RSA.generate(2048)
      jwk = JWT::JWK.new(key.public_key, kid: "current")
      issuer = "https://login.example"
      discovery = RackApi::Integrations::Discovery.new(issuer)
      allow(RackApi::Integrations::Discovery).to(receive(:new).and_return(discovery))
      allow(discovery).to(receive(:read).and_return({ "issuer" => issuer, "jwks_uri" => "#{issuer}/keys" },
        { "keys" => [jwk.export.stringify_keys] }))
      verifier = described_class.new(issuer: issuer, audience: "api", key: nil)
      claims = { iss: issuer, aud: "api", exp: Time.now.to_i + 30, tenant_id: "a", sub: "user", scope: "jobs:read" }
      token = "Bearer #{JWT.encode(claims, key, "RS256", kid: "current")}"
      resource = { tenant_id: "a", scope: "jobs:read" }
      expect(verifier.authorize!(token, :allowed?, resource, policy: ScopePolicy)["sub"]).to(eq("user"))
      expect { verifier.authorize!(token, :allowed?, resource.merge(tenant_id: "b"), policy: ScopePolicy) }
        .to(raise_error(RackApi::Errors::RequestError, "Forbidden"))
      expect { verifier.authorize!(token, :allowed?, resource.merge(scope: "jobs:cancel"), policy: ScopePolicy) }
        .to(raise_error(RackApi::Errors::RequestError, "Forbidden"))
      expect { discovery.key("unknown") }.to(raise_error(JWT::DecodeError))
      expect(discovery).to(have_received(:read).twice)

      replacement = OpenSSL::PKey::RSA.generate(2048)
      rotated = JWT::JWK.new(replacement.public_key, kid: "next")
      allow(discovery).to(receive(:read).and_return({ "issuer" => issuer, "jwks_uri" => "#{issuer}/keys" },
        { "keys" => [rotated.export.stringify_keys] }))
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      allow(Process).to(receive(:clock_gettime).and_call_original)
      allow(Process).to(receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(now + 11))
      fresh = "Bearer #{JWT.encode(claims, replacement, "RS256", kid: "next")}"
      expect(verifier.authorize!(fresh, :allowed?, resource, policy: ScopePolicy)["sub"]).to(eq("user"))
      expect { verifier.authorize!(token, :allowed?, resource, policy: ScopePolicy) }
        .to(raise_error(RackApi::Errors::RequestError, "Invalid access token"))
    end
  end

  RSpec.describe(RackApi::Integrations::Webhook) do
    it "dual signs during rotation and parses backoff instructions" do
      client = double("HTTP")
      allow(Faraday).to(receive(:new).and_return(client))
      target = { url: "https://shop.example", secret: SecureRandom.hex, previous_secret: SecureRandom.hex,
                 tenant: "shop", events: ["record.updated"] }
      subscriptions = RackApi::Subscriptions.new("WEBHOOK_SUBSCRIPTIONS" => JSON.generate(shop: target))
      expect { subscriptions.webhook("shop", "other") }.to(raise_error(ArgumentError))
      hook = subscriptions.webhook("shop", "shop")
      allow(client).to(receive(:post)) do |_, body, headers|
        input = "#{headers["X-Timestamp"]}.#{body}"
        expect(headers["X-Previous-Signature"]).to(eq(OpenSSL::HMAC.hexdigest("SHA256", target[:previous_secret], input)))
        double(status: 429, headers: { "retry-after" => "120" }, success?: false)
      end
      expect { hook.deliver("x", {}) }.to(raise_error(described_class::RetryLater) { |e| expect(e.delay).to(eq(120)) })
      expect(described_class::RetryLater.new("invalid").delay).to(eq(60))
    end
  end
end
