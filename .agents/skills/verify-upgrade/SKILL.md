---
name: verify-upgrade
description: Rehearse an upgrade from a trusted baseline in the Rack API template.
---

# Verify Upgrade

Use a full checkout with installed dependencies. Run bin/check-upgrade with a trusted ancestor and inspect the dry run, revision marker and API suite. Exercise bin/test-upgrade separately for conflicts. Preserve local settings.
