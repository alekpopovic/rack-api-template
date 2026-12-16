# frozen_string_literal: true

require_relative "../modules/runtime/boot"

RSpec.describe(RackApi::Runtime) do
  it "checks ranges, compares versions and restores prior settings" do
    data = []
    redis = double("Redis")
    store = double("Store")
    allow(store).to(receive(:redis).and_yield(redis))
    allow(redis).to(receive(:call) do |command, *args|
      case command
      when "EVAL" then data.unshift(args.last)
      when "LRANGE" then data
      when "LINDEX" then data.first
      end
    end)
    runtime = described_class.new("tenant", store: store)
    expect { runtime.publish("flag_beta" => 101) }.to(raise_error(ArgumentError))
    rule = { "percent" => 100, "segments" => ["pro"], "starts" => "2026-01-01T00:00:00Z", "ends" => "2026-02-01T00:00:00Z" }
    expect { runtime.publish("flag_beta" => rule.merge("percent" => 120)) }.to(raise_error(ArgumentError))
    runtime.publish("flag_beta" => rule)
    expect(runtime.variant("beta", "user", segments: ["pro"], now: Time.utc(2026, 1, 1))).to(eq("B"))
    expect(runtime.variant("beta", "user", now: Time.utc(2026, 1, 1))).to(eq("A"))
    expect(runtime.variant("beta", "user", segments: ["pro"], now: Time.utc(2026, 2, 1))).to(eq("A"))
    runtime.publish("flag_beta" => 100)
    runtime.publish("flag_beta" => 0)
    expect(runtime.diff(1)).to(eq("flag_beta" => [100, 0]))
    runtime.rollback(1)
    expect(runtime.variant("beta", "subject")).to(eq("B"))
  end
end
