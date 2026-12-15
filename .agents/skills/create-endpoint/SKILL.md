---
name: create-endpoint
description: Build a versioned Rack API endpoint.
---

# Create Endpoint

Use `bundle exec bin/generate endpoint users` with the requested resource for validation POSTs.
For other verbs edit config/routes.rb and review CORS methods in RackApi::Application.
Use render_success or render_collection.
Update docs/openapi.yaml and test 401, 422, success and cross-origin errors with make check.

For a typed resource use bin/generate resource with field:type arguments. Add --search for a GIN index. Inspect the profile under config/profiles when using --cache, --audit, --webhooks or --admin. Keep secrets out of generated examples.
Run make test-contract, regenerate SDKs with bin/generate sdk and review the OpenAPI diff. Check authorization for every included relation.
