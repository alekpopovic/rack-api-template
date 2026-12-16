---
name: review-architecture
description: Review module boundaries and optional boot paths in the Rack API template.
---

# Review Architecture

Follow config/boot.rb, RackApi::Modules and config/routes.rb. Compare bin/module validate, export and doctor with actual feature settings. Inspect active module migrations separately from the core sequence. Check default eager loading, worker boot and generated project packaging.
