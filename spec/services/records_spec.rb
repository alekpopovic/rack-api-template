# frozen_string_literal: true

RSpec.describe(Records::Create) do
  it "rejects tenant overrides, invalid IDs and non-object payloads" do
    service = described_class.new(instance_double(RecordRepository))
    base = { "external_id" => "id", "payload" => {} }
    [{ "tenant_id" => "other" }, { "external_id" => "" }, { "payload" => [] }].each do |override|
      expect { service.call(base.merge(override)) }.to(raise_error(RackApi::Errors::ValidationError))
    end
  end

  it "passes the external ID and exact payload to the repository" do
    repository = instance_double(RecordRepository)
    payload = { "value" => 1 }
    expect(repository).to(receive(:create).with("x", payload).and_return(:row))
    expect(described_class.new(repository).call({ "external_id" => "x", "payload" => payload })).to(eq(:row))
  end
end

RSpec.describe(Records::Delete) do
  it "marks the supplied version deleted in a single change" do
    repository = instance_double(RecordRepository)
    stub_const("Sequel", Module.new) unless defined?(Sequel)
    stub_const("Sequel::CURRENT_TIMESTAMP", Object.new) unless defined?(Sequel::CURRENT_TIMESTAMP)
    expect(repository).to(receive(:change).with("row", 5, "deleted") do |&block|
      changes = block.call
      expect(changes.keys).to(eq([:deleted_at]))
      expect(changes.fetch(:deleted_at)).to(eq(Sequel::CURRENT_TIMESTAMP))
      :deleted
    end)
    expect(described_class.new(repository).call(id: "row", version: 5)).to(eq(:deleted))
  end
end

RSpec.describe(Records::Update) do
  it "validates the supplied document and merges only partial object updates" do
    stub_const("Sequel", Module.new) unless defined?(Sequel)
    allow(Sequel).to(receive(:pg_jsonb) { |value| [:json, value] })
    input = { "payload" => { "new" => true } }
    previous = { "old" => 1, "new" => false }
    repository = instance_double(RecordRepository)
    service = described_class.new(repository)
    expect { service.call({}, id: "row", version: 2) }.to(raise_error(RackApi::Errors::ValidationError))
    expect(repository).to(receive(:change).with("row", 2, "updated").and_yield({}))
    expect { service.call(input, id: "row", version: 2, partial: true) }.to(raise_error(KeyError))
    [[false, previous], [true, previous], [true, 1]].each do |partial, old|
      expect(service).to(receive(:validate).with(input, partial: partial).and_call_original)
      expect(repository).to(receive(:change).with("row", 2, "updated") do |&block|
        expected = partial && old == previous ? previous.merge(input["payload"]) : input["payload"]
        expect(block.call(payload: old)).to(eq(payload: [:json, expected]))
        :updated
      end)
      options = partial ? { partial: true } : {}
      expect(service.call(input, id: "row", version: 2, **options)).to(eq(:updated))
    end
  end
end
