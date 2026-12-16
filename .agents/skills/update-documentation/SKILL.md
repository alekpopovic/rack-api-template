---
name: update-documentation
description: Synchronize guides, API schemas and generated SDKs in this Rack API template.
---

Review README.md, docs/operations.md, docs/upgrades.md and .env.example. Update docs/openapi.yaml for route changes and keep the documented examples aligned with bin/generate-client.

Run make routes docs site. Check search and the tutorial in tmp/site/index.html. Confirm examples use disposable data. Do not include generated local headers or private links.
