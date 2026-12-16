---
name: performance-review
description: Measure latency, throughput and Ruby memory use in this Rack API template.
---

Establish a baseline using make benchmark and make regression BASE_REF=REF. Compare the same load profile, GC settings, CPU limits and worker counts.

Use make test-matrix, test-spike or test-soak on isolated Docker images. Correlate p95, error rate, allocation counts, GC and RSS. Record duration and sample size, including shortened runs.
