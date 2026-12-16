---
name: create-webhook
description: Implement signed webhook delivery and replay in this Rack API template.
---

Run bundle exec bin/generate webhook NAME. Inspect RackApi::Subscriptions, RackApi::Events and Outbox. Write events in the same transaction as the resource and retain the original ID through retries.

Verify schema selection, tenant filtering, signature rotation, Retry-After and permanent failures with local stubs. Use bin/webhook-test only for an authorized destination.
