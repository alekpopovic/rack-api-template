---
name: create-endpoint
description: Build a versioned Rack API endpoint.
---

# Create Endpoint

Use `bundle exec bin/generate endpoint users` with the requested resource for validation POSTs.
For other verbs edit config/routes.rb and review CORS methods in RackApi::Application.
Use render_success or render_collection.
Update docs/openapi.yaml and test 401, 422, success and cross-origin errors with make check.
