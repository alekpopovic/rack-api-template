---
name: review-module-graph
description: Audit module dependencies and version ranges in the Rack API template.
---

# Review Module Graph

Run bin/module validate and bin/module plan with the proposed combination. Inspect requires, versions, conflicts and competing settings. Compare the actual installation order with the diagram in web/Architecture.vue. Add cycle and transitive conflict examples in spec/modules_spec.rb.
