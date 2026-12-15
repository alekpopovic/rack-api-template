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

For Ruby upgrades compare the pinned ruby/setup-ruby version manifest with
.ruby-version in all workflows. Confirm the lockfile and Docker build use that
version. Inspect the individual failed step on GitHub if local CI passes.
Verify a generated project by installing the built gem into a temporary GEM_HOME.

Run make deploy-check before a rollout. Verify each environment overlay and inspect the target Service, ingress controller, TLS issuer and worker queue isolation. Run bin/test-failover on an isolated Docker host. Keep both application versions compatible with the migrated schema. Helm rollback flags are tested offline and still require a staging rehearsal.
