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
