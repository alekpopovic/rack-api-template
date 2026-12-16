# frozen_string_literal: true

RSpec.describe(RackApi::Workflow) do
  it "plans parallel work, waits for approval and dispatches compensation on failure" do
    flow = described_class.new(<<~YAML)
      version: 1
      nodes:
        invoice: {items: [one]}
        notice: {items: [two]}
        refund: {items: [undo], after: [invoice], "on": failed, approval: true, event: paid}
    YAML
    expect(flow.ready(states: {})).to(eq(%w[invoice notice]))
    repo = double("Tenant repository")
    expect(repo).to(receive(:enqueue).with(["undo"]).and_return(id: "job"))
    expect(described_class.new(flow.export).dispatch(repo, states: { "invoice" => "failed", "notice" => "running" },
      events: ["paid"], approvals: ["refund"])).to(eq("refund" => "job"))
    expect { described_class.new("version: 1\nnodes: {one: {items: [a], after: [one]}}") }.to(raise_error(ArgumentError))
  end
end
