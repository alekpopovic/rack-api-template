---
name: create-tenant
description: Prepare a dedicated tenant deployment in the Rack API template.
---

# Create Tenant

Use bin/onboard with a new tenant ID, schema or database, domain and rate limit. Review the private output in tmp/tenants locally. Check API and worker connection roles, Redis isolation and domain routing. Verify cross-tenant denial with separate test logins and rehearse recovery before cutover.
