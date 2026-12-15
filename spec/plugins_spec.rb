# frozen_string_literal: true

RSpec.describe(RackApi::Plugins) do
  it "delivers immutable events and isolates a failed observer" do
    stub_const("RackApi::Plugins::HANDLERS", Concurrent::Map.new)
    events = []
    described_class.register(:broken) { raise "broken" }
    described_class.register(:collect) { |event| events << event }
    expect { described_class.register(:collect) {} }.to(raise_error(ArgumentError))
    expect(RackApi.logger).to(receive(:warn).with(hash_including(event: "plugin_failed")))
    described_class.emit(status: 200)
    expect(events.first).to(be_frozen)
    expect(events.first.fetch(:status)).to(eq(200))
  end
end
