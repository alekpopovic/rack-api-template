---
name: update-openapi
description: Maintain OpenAPI 3.1 and response contract tests.
---

# Update Openapi

Edit docs/openapi.yaml using the existing ApiKey scheme, public health overrides and shared error responses.
Preserve unversioned response shapes.
Compare real :http responses with JSONSchemer.openapi in spec/requests/v1_spec.rb.
Run make docs and verify /openapi.json in a docs-enabled environment.
