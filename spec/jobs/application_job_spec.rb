# frozen_string_literal: true

RSpec.describe(ApplicationJob) do
  it "propagates request context to the worker and restores it on failure" do
    payload = { "class" => "HelloJob" }
    Sidekiq::Context.with(request_id: "test-id") do
      RackApi::Instrumentation::Jobs::Client.new.call(HelloJob, payload, "default", nil) { true }
    end
    expect(payload["request_id"]).to(eq("test-id"))
    allow(RackApi.logger).to(receive(:info))
    expect do
      RackApi::Instrumentation::Jobs::Server.new.call(HelloJob.new, payload, "default") do
        expect(Sidekiq::Context.current[:request_id]).to(eq("test-id"))
        raise "temporary"
      end
    end.to(raise_error("temporary"))
    expect(Sidekiq::Context.current[:request_id]).to(be_nil)
  end

  it "releases failed work, retries and skips completed deliveries" do
    redis = double("Redis")
    allow(Sidekiq).to(receive(:redis).and_yield(redis))
    allow(redis).to(receive(:call).and_return(nil, 1, nil, "OK", "done", "busy"))
    job = described_class.new
    expect { job.once("id") { raise "temporary" } }.to(raise_error("temporary"))
    count = 0
    2.times { job.once("id") { count += 1 } }
    expect(count).to(eq(1))
    expect { job.once("id") { raise "duplicate" } }.to(raise_error("Job in progress"))
  end

  it "classifies permanent failures and bounds the retry delay" do
    policy = described_class.sidekiq_retry_in_block
    expect(policy.call(1, ArgumentError.new)).to(eq(:kill))
    expect(policy.call(1, RuntimeError.new)).to(be_between(30, 40))
    expect(policy.call(10, RuntimeError.new)).to(eq(3600))
  end
end
