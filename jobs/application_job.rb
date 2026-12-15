# frozen_string_literal: true

class ApplicationJob
  include Sidekiq::Job

  sidekiq_options queue: "default", retry: 5, backtrace: 5

  class << self
    def retry_delay(count)
      [15 * (2**count) + rand(0..10), 3600].min
    end
  end

  sidekiq_retry_in do |count, exception|
    exception.is_a?(ArgumentError) ? :kill : ApplicationJob.retry_delay(count)
  end

  FINISH = <<~LUA
    if redis.call('GET',KEYS[1]) ~= ARGV[1] then return 0 end
    if ARGV[2] == 'done' then
      return redis.call('SET',KEYS[1],'done','EX',ARGV[3])
    end
    return redis.call('DEL',KEYS[1])
  LUA

  # An interrupted job can run again after the lease. Keep side effects idempotent.
  def once(key, ttl: 86_400, lease: 60)
    name = "#{RackApi.settings.app_name}:job:#{self.class}:#{Digest::SHA256.hexdigest(key)}"
    owner = SecureRandom.uuid
    existing = Sidekiq.redis { |redis| redis.call("SET", name, owner, "EX", lease, "NX", "GET") }
    return if existing == "done"
    raise "Job in progress" if existing

    begin
      yield
      completed = true
    ensure
      Sidekiq.redis { |redis| redis.call("EVAL", FINISH, 1, name, owner, completed ? "done" : "release", ttl) }
    end
  end
end
