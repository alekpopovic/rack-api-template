---
name: create-service
description: Implement domain services with dry-validation.
---

# Create Service

Use `bundle exec bin/generate service users/create`.
Replace the identity example with the domain behavior.
Keep call(input) for ApplicationService.call.
Map contract failures to RackApi::Errors::ValidationError.
Inject external dependencies through the constructor and test failure paths under spec/services.
