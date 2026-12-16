# frozen_string_literal: true

require_relative "../modules/notifications/boot"

RSpec.describe(RackApi::Notifications) do
  it "uses preferences, counts provider errors and escapes HTML" do
    store = double("Store")
    redis = double("Redis")
    allow(store).to(receive(:redis).and_yield(redis))
    expect(redis).to(receive(:call).with("HGET", anything, "u").and_return('["telegram"]'))
    expect(redis).to(receive(:call).with("HINCRBY", anything, "telegram:failed", 1))
    provider = double("Telegram")
    expect(provider).to(receive(:post).with("/send", { chat_id: "u", text: "hi" }).and_return(double(success?: false)))
    adapter = described_class.provider("telegram", provider, "/send", ->(user) { user })
    service = described_class.new("demo", channels: { "telegram" => adapter }, store: store)
    expect(service.deliver("u", "hi")).to(eq("telegram" => "failed"))
    expect(described_class.html("{{message}}", "<b>")).to(eq("&lt;b&gt;"))
  end
end
