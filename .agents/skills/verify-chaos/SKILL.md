---
name: verify-chaos
description: Rehearse dependency failures and phased recovery in the Rack API template.
---

# Verify Chaos

Inspect bin/check-extended and the disposable network name. Run make check-extended on a dedicated image. Verify liveness while readiness fails, then restore Redis before PostgreSQL and compare record counts. Use the webhook timeout example to check stable event IDs.
