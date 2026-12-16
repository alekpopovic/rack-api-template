---
name: create-deployment
description: Prepare Docker, Helm and Terraform deployment plans in this Rack API template.
---

Review ops/environments, the chart, ingress controller, secrets references and worker queue ownership. Render the intended overlay and run make deploy-check. Use terraform init -backend=false and validate in the selected provider directory.

Exercise the migration and restore in isolation. Document the cutover and rollback criteria. Keep publication, applying infrastructure and production switching separate from manifest generation.
