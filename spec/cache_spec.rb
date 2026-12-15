# frozen_string_literal: true

RSpec.describe(RackApi::Cache) do
  it "serves stale data during refresh and releases leases on failure" do
    cache = described_class.new("shop", "key")
    stale = JSON.generate(data: "old", expires: 0)
    allow(described_class).to(receive(:redis).and_return(stale, nil, nil, "OK", 1))
    expect(cache.fetch(ttl: 30) { raise "busy" }).to(eq("old"))
    expect { cache.fetch(ttl: 30) { raise "failed" } }.to(raise_error("failed"))
    expect(described_class).to(have_received(:redis).with("EVAL", described_class::RELEASE, 1, anything, anything))
  end

  it "uses a distinct application cache pool when configured" do
    pool = double("CachePool")
    allow(RackApi.settings).to(receive(:cache_url).and_return("redis://localhost"))
    allow(RedisClient).to(receive(:config).and_return(double(new_pool: pool)))
    allow(pool).to(receive(:call).and_return(1))
    expect(described_class.new("shop", "version").invalidate).to(eq(1))
  ensure
    described_class.instance_variable_set(:@pool, nil)
  end
end
