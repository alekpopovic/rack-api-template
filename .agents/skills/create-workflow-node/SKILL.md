---
name: create-workflow-node
description: Extend workflow node editing and execution in the Rack API template.
---

# Create Workflow Node

Review views/workflow.js, RackApi::Workflow and modules/jobs/boot.rb. Preserve the serialized graph format and tenant boundary. Validate node IDs, items and parent conditions before dispatch. Test export, reload, cycle rejection and concurrent ticks against disposable PostgreSQL.
