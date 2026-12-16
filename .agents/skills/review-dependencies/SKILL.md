---
name: review-dependencies
description: Audit Ruby locks and isolated optional tools in the Rack API template.
---

# Review Dependencies

Compare Gemfile.lock to .ruby-version and both Dockerfiles. Inspect module Gemfiles and ops/quality separately. Run bin/quality --online and bundle exec bundle-audit check --update. Distinguish outdated packages, incompatible Ruby constraints and confirmed advisories.
