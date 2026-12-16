---
name: create-auth
description: Configure OIDC login and scoped team access in this Rack API template.
---

Inspect CheckApiKey, ScopePolicy and modules/auth/README.md. Configure audience and issuer per deployment. Separate tenant API keys from identity claims and administrator subjects.

Exercise missing, expired, wrong-tenant and insufficient-role claims using local signing fixtures. Verify key rotation and MFA requirements. Keep generated realm files and provider credentials outside Git.
