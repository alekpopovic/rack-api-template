# frozen_string_literal: true

RSpec.describe(ApplicationService) do
  it "passes through positional arguments, keyword arguments and blocks" do
    implementation = Class.new(described_class) do
      def call(value, factor:)
        yield(value * factor)
      end
    end
    expect(implementation.call(3, factor: 2) { |number| number + 1 }).to(eq(7))
  end
end
