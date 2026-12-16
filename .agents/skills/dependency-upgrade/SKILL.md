---
name: dependency-upgrade
description: Upgrade locked Ruby dependencies with regression tests in this Rack API template.
---

Use the Ruby version from .ruby-version. Scope bundle update to the requested gems and inspect transitive changes in Gemfile.lock. Check optional integrations and native Docker builds.

Run bundle exec bundle-audit check --update, make check and make coverage. For image or boot changes run make build smoke and check-extended. Verify the packaged template on a fresh generated application.
