# frozen_string_literal: true

RSpec.describe(Examples::Validate) do
  it "returns only allowlisted fields" do
    expect(described_class.call({ email: "user@example.com", password: "secret" })).to(eq(email: "user@example.com", valid: true))
  end

  it "raises a typed validation error" do
    expect { described_class.call({}) }.to(raise_error(RackApi::Errors::ValidationError) do |error|
      expect(error.errors.keys.sort).to(eq([:email, :password]))
    end)
  end
end
