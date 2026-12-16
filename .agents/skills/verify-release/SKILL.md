---
name: verify-release
description: Verify release artifacts and CI evidence in the Rack API template.
---

# Verify Release

Resolve the candidate commit and compare it with the release workflow and changelog. Run bin/ci-status for that SHA, make package, bin/check-package and bin/check-presets. Inspect architecture digests and verify available signatures against the expected workflow identity. Report missing evidence separately from failed checks.
