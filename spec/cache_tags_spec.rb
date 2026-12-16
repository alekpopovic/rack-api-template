# frozen_string_literal: true

RSpec.describe(RackApi::Cache) do
  it "warms tagged data, rotates generations for one tenant and bounds negative TTL" do
    values = {}
    allow(described_class).to(receive(:redis) do |command, key, value, *args|
      case command
      when "GET" then values[key]
      when "SET" then values[key] = value
      when "EVAL"
        expect(args.last).to(eq(5))
        values[args.first] = args[3]
      end
    end)
    loader = ->(_key) {}
    described_class.warm("a", ["item"], ttl: :auto, tags: ["sale"], &loader)
    described_class.invalidate_tag("b", "sale")
    described_class.new("a", "item", tags: ["sale"]).fetch(ttl: 60) { raise }
    described_class.invalidate_tag("a", "sale")
    called = false
    described_class.new("a", "item", tags: ["sale"]).fetch(ttl: 60) do
      called = true
      nil
    end
    expect(called).to(be(true))
  end
end

RSpec.describe("Concurrent cache misses") do
  it "reuses the lease owner's value once published" do
    cache = RackApi::Cache.new("demo", "concurrent")
    allow(cache).to(receive(:sleep))
    allow(RackApi::Cache).to(receive(:redis).and_return(nil, nil, nil, JSON.generate(data: "ready")))
    expect(cache.fetch(ttl: 30) { raise "Duplicate work" }).to(eq("ready"))
  end
end
