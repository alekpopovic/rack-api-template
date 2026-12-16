# frozen_string_literal: true

RSpec.describe(RecordPolicy) do
  it "binds reads to the exact scope and tenant" do
    expect(described_class.new({}, { tenant_id: "one" }).show?).to(be(false))
    expect(described_class.new({ "tenant_id" => "one" }, { tenant_id: "one" }).show?).to(be(false))
    expect { described_class.new({}, {}).show? }.to(raise_error(KeyError))
    [nil, "", "write", "records:readable", "records:read", "write records:read more"].each do |scope|
      ["one", "two"].each do |tenant|
        result = described_class.new({ "tenant_id" => tenant, "scope" => scope }, { tenant_id: "one" }).show?
        expect(result).to(eq(tenant == "one" && ["records:read", "write records:read more"].include?(scope)))
      end
    end
  end
end
