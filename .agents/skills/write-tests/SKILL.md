---
name: write-tests
description: Add focused RSpec coverage to the Rack API.
---

# Write Tests

Use :http and settings_for from spec/spec_helper.rb.
Use log_output for redaction checks and stub Sidekiq.redis for the default suite.
Assert the error code, request ID and allowed origin.
Exercise real Redis interactions in bin/smoke-image.
Run the changed specs and make check.
Use make integrations coverage for optional adapters.
