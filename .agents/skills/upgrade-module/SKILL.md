---
name: upgrade-module
description: Rehearse a single module upgrade or rollback in the Rack API template.
---

# Upgrade Module

Read docs/upgrades.md. Record bin/module versions, the prior full source commit and enabled dependents. Use a clean disposable checkout for bin/module upgrade. Preview module-migrate and verify module-rollback on a restored database before switching the application code.
