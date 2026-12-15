# frozen_string_literal: true

RSpec.describe(Records::ListContract) do
  it "accepts exactly the supported range on generated pagination boundaries" do
    rng = Random.new(RSpec.configuration.seed)
    contract = described_class.new
    150.times do
      limit = rng.rand(-50..150)
      expect(contract.call("limit" => limit.to_s).success?).to(eq(limit.between?(1, 100)))
    end
  end

  it "rejects arbitrary nested values for scalar filters" do
    rng = Random.new(RSpec.configuration.seed)
    contract = described_class.new
    100.times do
      key = %w[cursor sort fields external_id search].sample(random: rng)
      value = Array.new(rng.rand(1..10)) { rng.rand(65..90).chr }
      expect(contract.call(key => { "value" => value }).failure?).to(be(true))
    end
  end
end
