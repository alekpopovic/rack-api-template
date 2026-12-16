# frozen_string_literal: true

require_relative "../modules/search/boot"

RSpec.describe(RackApi::Search) do
  it "isolates indexes, filters payloads and uses SQL on failure" do
    client = double("Client")
    index = described_class.new("one", connection: client)
    expect(index.path).not_to(eq(described_class.new("two").path))
    ok = double("Response", success?: true, body: "{}")
    expect(client).to(receive(:run_request).with(:patch, anything, anything, {}).and_return(ok))
    expect(client).to(receive(:run_request).with(:delete, anything, nil, {}).and_return(ok))
    expect(client).to(receive(:run_request).with(:post, anything, satisfy { |data| !data.include?("private") }, {}).and_return(ok))
    index.rebuild([{ id: 1, external_id: "sku", payload: "private" }])
    expect(client).to(receive(:run_request).and_return(double(success?: false)))
    expect(index.suggest("sk", nil) { |q| q }).to(eq("sk"))
  end
end
