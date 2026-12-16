# frozen_string_literal: true

require_relative "../modules/ai/boot"

RSpec.describe(RackApi::Assistant) do
  it "constrains provider responses to known builder options" do
    provider = double("Provider")
    assistant = described_class.new("demo", client: provider)
    allow(assistant).to(receive(:reserve))
    allow(ENV).to(receive(:fetch).and_call_original)
    allow(ENV).to(receive(:fetch).with("AI_MODEL").and_return("fake"))
    allow(ENV).to(receive(:fetch).with("AI_PROVIDER", "openai").and_return("ollama", "anthropic"))
    body = JSON.generate(choices: [{ message: { content: JSON.generate(preset: "saas", extra: ["admin"]) } }])
    expect(provider).to(receive(:post).with("chat/completions", anything).and_return(double(success?: true, body: body)))
    expect(assistant.project("Subscriptions")[:preset]).to(eq("saas"))
    invalid = JSON.generate(content: [{ text: JSON.generate(preset: "saas", extra: ["unknown"]) }])
    expect(provider).to(receive(:post).with("messages", anything).and_return(double(success?: true, body: invalid)))
    expect { assistant.project("Unknown") }.to(raise_error(ArgumentError))
  end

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
