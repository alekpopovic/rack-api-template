---
name: optimize-cache
description: Measure and tune tenant cache behavior in the Rack API template.
---

# Optimize Cache

Compare Cache.inefficient with Redis memory and per-process hit rates. Preserve lock ownership in Lua and cluster hash slots. Recreate tagged lookups after invalidation and test short negative entries with spec/cache_tags_spec.rb. Compare warm and cold runs for the same record version.
