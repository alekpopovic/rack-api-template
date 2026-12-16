---
name: fix-performance
description: Investigate latency and allocation regressions in the Rack API template.
---

# Fix Performance

Compare make regression against a known BASE_REF. Use make flamegraph and bin/incident to locate repeated SQL and allocation growth. Reproduce on a fixed route with matching YJIT and concurrency. Report sample counts, p95 and allocation deltas after the change.
