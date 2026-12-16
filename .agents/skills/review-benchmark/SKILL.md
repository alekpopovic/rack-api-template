---
name: review-benchmark
description: Compare release benchmark measurements in the Rack API template.
---

# Review Benchmark

Run bin/performance-report with the current short SHA. Compare samples with matching Ruby, YJIT and request counts. Check p95 latency, process CPU time, resident memory and sequential throughput. Reproduce an apparent regression with bin/regression before attributing it to a commit.
