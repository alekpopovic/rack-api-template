---
name: verify-platform
description: Verify local Rack services and recovery in the Rack API template.
---

# Verify Platform

Check existing Compose projects and ports before local startup. Inspect readiness and run make platform-check and make test-browser on a configured local platform. Run isolated checks with make ci. Review bin/recovery status separately and identify any untested external adapters.

Use `.agents/skills/verify-platform/scripts/check-modules` for an isolated checkout of committed code. It expects the module dependencies in the local gem cache. It exercises GraphQL batching and combined boot without production accounts.
