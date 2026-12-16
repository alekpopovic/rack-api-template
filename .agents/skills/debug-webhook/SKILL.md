---
name: debug-webhook
description: Trace failed deliveries and deferred retries in the Rack API template.
---

# Debug Webhook

Follow Outbox, DispatchOutboxJob and RackApi::Integrations::Webhook. Compare delivery_attempts with available_at, Retry-After and the stable event ID. Reproduce the failure in a fake provider before considering replay. Keep signing material out of logs.
