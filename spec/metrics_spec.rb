# frozen_string_literal: true

RSpec.describe(RackApi::Metrics, :http) do
  let(:settings) { settings_for("MONITORING_ENABLED" => "true", "METRICS_TOKEN" => "m" * 48) }

  it "authenticates scrapes and records bounded latency buckets" do
    redis = double("Redis")
    allow(Sidekiq).to(receive(:redis).and_yield(redis))
    allow(redis).to(receive(:pipelined).and_yield(redis))
    allow(redis).to(receive(:call).and_return({}))
    allow(Sidekiq::Stats).to(receive(:new).and_return(double(failed: 1, dead_size: 2)))
    allow(Sidekiq::Queue).to(receive(:new).and_return(double(latency: 0.2, size: 3)))
    allow(Sidekiq::ProcessSet).to(receive(:new).and_return([{ "identity" => "example", "rss" => 2 }]))
    get "/examples"
    expect(redis).to(have_received(:call).with("HINCRBY", "rack-api:http_metrics", "status_4xx", 1))
    get "/metrics"
    expect(last_response.status).to(eq(401))
    header "Authorization", "Bearer #{settings.metrics_token}"
    allow(redis).to(receive(:call).with("HGETALL", "rack-api:http_metrics")
      .and_return({ "examples#show:count" => "1", "examples#show:queries" => "2" }))
    get "/metrics"
    expect(last_response.body).to(include("rack_active_requests 0", 'rack_sql_queries_total{route="examples#show"} 2'))
    expect(last_response.body).to(include("rack_worker_memory_bytes", "rack_gc_seconds_total", "rack_yjit_enabled", "sidekiq_dead 2", "rack_http_duration_seconds_bucket"))
  end
end
