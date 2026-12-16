---
name: debug-queue
description: Diagnose delayed or duplicated workflow dispatch in the Rack API template.
---

# Debug Queue

Compare the low queue backlog and available DB connections with WORKFLOW_PARALLELISM. Trace ProcessBatchJob, WorkflowTickJob and the workflow revision timestamp. Check paused and finished flags before retrying. Reproduce races with the parallel claims example in spec/integrations/records_spec.rb.
