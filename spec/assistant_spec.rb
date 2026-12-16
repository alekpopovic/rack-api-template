# frozen_string_literal: true

require_relative "../modules/ai/boot"

RSpec.describe(RackApi::Assistant) do
  it "blocks raw logs and stops before inference when the budget is exhausted" do
    redis = double("Redis", call: 0)
    store = double("Store")
    allow(store).to(receive(:redis).and_yield(redis))
    allow(ENV).to(receive(:fetch).and_call_original)
    allow(ENV).to(receive(:fetch).with("AI_MODEL").and_return("local"))
    allow(ENV).to(receive(:fetch).with("AI_DAILY_BUDGET").and_return("100"))
    assistant = described_class.new("one", store: store, client: double("Provider"))
    expect { assistant.explain("raw") }.to(raise_error(ArgumentError))
    expect { assistant.explain(503) }.to(raise_error(RangeError))
  end
end
