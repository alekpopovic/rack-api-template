---
name: review-scalability
description: Assess throughput and capacity constraints in the Rack API template.
---

# Review Scalability

Map Puma and Sidekiq concurrency to PostgreSQL and Redis limits. Establish request mix, latency budget and queue delay. Run make benchmark and bin/load-image on an isolated image. Compare throughput, p95, errors and saturation at matching concurrency before recommending capacity changes.
