---
name: review-readiness
description: Interpret a production readiness score in the Rack API template.
---

# Review Readiness

Run bin/readiness --json in the intended environment with access to its services. Examine failed checks and compare restore timestamps to UTC. Use bash spec/readiness.sh for isolated checks and --strict for a release gate. Confirm deployed health separately.
