# frozen_string_literal: true

RSpec.describe(ProcessBatchJob) do
  it "limits workflow fan-out to idle connections and slows down on backlog" do
    allow(RackApi.settings).to(receive(:workflow_parallelism).and_return(5))
    pool = Struct.new(:max_size, :allocated).new(6, [1, 2])
    expect(subject.workflow_limit(pool, 0)).to(eq(4))
    expect(subject.workflow_limit(pool, 4)).to(eq(2))
    expect(subject.workflow_limit(pool, 100)).to(eq(1))
    pool.max_size = 2
    expect(subject.workflow_limit(pool, 0)).to(eq(0))
  end
end
