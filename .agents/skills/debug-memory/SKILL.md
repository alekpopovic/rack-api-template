---
name: debug-memory
description: Investigate Ruby process memory growth in the Rack API template.
---

# Debug Memory

Run bundle exec bin/memory-check with consistent MEMORY_ROUNDS and Ruby settings. Compare retained objects, RSS and allocations after warmup. Separate worker and web samples. Repeat the same workload after fixing a suspected retention path and report the range across runs.
