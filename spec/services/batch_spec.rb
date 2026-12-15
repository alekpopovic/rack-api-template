# frozen_string_literal: true

RSpec.describe(Batches::Submit) do
  it "normalizes arbitrary permutations and duplicate IDs to the same batch" do
    random = Random.new(RSpec.configuration.seed)
    repository = instance_double(BatchRepository)
    service = described_class.new(repository)
    30.times do
      ids = Array.new(random.rand(1..30)) { random.rand(1..100).to_s }
      expect(repository).to(receive(:enqueue).with(ids.uniq.sort).and_return(:queued))
      expect(service.call({ "external_ids" => (ids + ids).shuffle(random: random) })).to(eq(:queued))
    end
  end

  it "preserves scheduling, priority and dependency" do
    repository = instance_double(BatchRepository)
    options = { run_at: "2028-01-01T12:00:00Z", priority: 6, depends_on: SecureRandom.uuid }
    expect(repository).to(receive(:enqueue).with(["item"], **options).and_return(:queued))
    expect(described_class.new(repository).call(options.merge(external_ids: ["item"]))).to(eq(:queued))
  end

  it "rejects malformed IDs before scheduling" do
    service = described_class.new(instance_double(BatchRepository))
    expect { service.call({ "external_ids" => ["bad id"] }) }.to(raise_error(RackApi::Errors::ValidationError) do |error|
      expect(error.errors).to(be_a(Hash))
      expect(error.errors).to(eq(external_ids: ["must contain valid external IDs"]))
    end)
  end
end
