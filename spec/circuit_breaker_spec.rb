# frozen_string_literal: true

RSpec.describe(RackApi::CircuitBreaker) do
  it "stops calls after five transient failures and probes after cooldown" do
    time = 0
    breaker = described_class.new(clock: -> { time })
    5.times { expect { breaker.call { raise "timeout" } }.to(raise_error("timeout")) }
    expect { breaker.call { raise "unexpected" } }.to(raise_error(described_class::Open))
    time = 30
    expect(breaker.call { :ok }).to(eq(:ok))
    expect { breaker.call { raise ArgumentError } }.to(raise_error(ArgumentError))
  end
end
