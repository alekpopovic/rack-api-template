---
name: create-workflow
description: Design scheduled Sidekiq job dependency graphs in this Rack API template.
---

Use SubmitBatchContract and BatchRepository. Keep parents tenant-scoped. Choose completed, failed or always and distinguish the legacy depends_on field from parents.

Exercise pause, recovery from the last committed chunk, cancellation and limits in spec/integrations/records_spec.rb. Check Fugit preview and the Edges page. Verify the worker can boot with HTTP credentials absent.
