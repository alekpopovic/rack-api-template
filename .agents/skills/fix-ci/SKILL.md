---
name: fix-ci
description: Diagnose GitHub Actions failures by job and SHA in this Rack API template.
---

Identify failing jobs at the current commit. Separate failures from concurrency cancellations. Inspect the earliest failing step and reproduce with matching Ruby and BUNDLE_WITH.

Use actionlint and bin/ci-scope. Run the affected Make targets and compare OpenAPI with both the base and the latest release. Keep required checks enabled. Confirm the final remote run after an authorized push.
