# frozen_string_literal: true

module RackApi
  class WorkflowRun
    def initialize(db, tenant)
      @db = db
      @tenant = tenant
      @runs = db[:workflow_runs].where(tenant: tenant)
      @jobs = db[:batch_jobs].where(tenant_id: tenant)
      @repository = BatchRepository.new(db, tenant: tenant)
    end

    def start(yaml)
      flow = Workflow.new(yaml)
      id = SecureRandom.uuid
      @runs.insert(tenant: @tenant, id: id, definition: flow.export, progress: JSON.generate(jobs: {}, approvals: [], events: []))
      id
    end

    def advance(id, action = "tick", value = nil)
      @db.transaction do
        scope = @runs.where(id: id)
        row = scope.for_update.first || raise(KeyError)
        progress = JSON.parse(row[:progress])
        mapping = progress.fetch("jobs")
        states = @jobs.where(id: mapping.values).to_hash(:id, :state)
        input = mapping.transform_values { |job| states.fetch(job) }
        paused = row[:paused]
        case action
        when "pause" then paused = true
        when "resume" then paused = false
        when "event", "approve"
          raise ArgumentError unless value&.match?(/\A[\w.-]{1,128}\z/)

          progress[action == "event" ? "events" : "approvals"] |= [value]
        when "status" then next progress.merge("states" => input, "paused" => paused, "finished" => row[:finished])
        when "tick" then nil
        else raise ArgumentError
        end
        flow = Workflow.new(row[:definition])
        unless paused || row[:finished]
          mapping.merge!(flow.dispatch(@repository, states: input, events: progress["events"], approvals: progress["approvals"]))
        end
        finished = flow.settled?(input)
        scope.update(progress: JSON.generate(progress), paused: paused, finished: finished, updated_at: Time.now)
        mapping
      end
    end
  end
end
