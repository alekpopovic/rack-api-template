# frozen_string_literal: true

RSpec.describe(ExampleContract) do
  it "honors size limits across generated strings" do
    rng = Random.new(42)
    contract = described_class.new
    ([0, 1, 1024, 1025] + Array.new(40) { rng.rand(0..1500) }).each do |length|
      result = contract.call(email: "user@example.com", password: "x" * length)
      expect(result.success?).to(eq((1..1024).cover?(length)))
    end
  end
end
