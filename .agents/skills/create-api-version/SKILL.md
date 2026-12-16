---
name: create-api-version
description: Introduce a version alongside existing routes in the Rack API template.
---

# Create API Version

Trace v1 and v2 records from config/routes.rb. Preserve scope and authentication checks. Exercise a shared contract against both versions and keep deprecation headers scoped to the retiring version. Update docs/openapi.yaml and run make routes.
