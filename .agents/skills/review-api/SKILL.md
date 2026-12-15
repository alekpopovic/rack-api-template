---
name: review-api
description: Review Rack API changes for regressions and test gaps.
---

# Review Api

Trace changes through config/routes.rb, RackApi::Application and RequestContext.
Check dashboard separation, authentication, CORS error responses, validation, idempotency scope and secret-free logs.
Check behavior during Redis outages.
Report actionable findings with file locations and separate observations from assumptions.
