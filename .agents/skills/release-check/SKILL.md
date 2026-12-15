---
name: release-check
description: Verify local release readiness for the Rack API image.
---

# Release Check

Compare .github/workflows/test.yml and build.yml.
Run make ci with a local IMAGE tag.
Check default and optional test suites, audit, benchmark and the disposable Redis smoke run.
Report failed steps and unverified dependencies.
Release verification ends before publishing images, pushing Git changes or deploying.
