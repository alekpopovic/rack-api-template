# frozen_string_literal: true

require_relative "../modules/billing/revenue"

RSpec.describe(RackApi::Revenue) do
  it "annualizes without rounding early and separates currencies and delinquent contracts" do
    report = described_class.new
    item = { quantity: 2, price: { unit_amount: 1001, recurring: { interval: "year" } } }
    report.ingest(status: "active", currency: "eur", items: { data: [item] })
    report.ingest(status: "past_due", currency: "usd")
    expect(report.report.first).to(include(mrr_minor: 167, arr_minor: 2002))
    expect(report.report.last).to(include(mrr_minor: 0, failed: 1))
  end
end
