---
name: run-endurance
description: Measure sustained load and memory growth in the Rack API template.
---

# Run Endurance

Choose SOAK_DURATION and an isolated test image before running make test-soak. Read tmp/endurance/resources.jsonl and summary.json together. Compare steady-state memory after warmup, throughput and p95. Distinguish a short harness check from a complete endurance measurement.
