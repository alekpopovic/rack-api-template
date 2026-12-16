---
name: create-sso
description: Configure and test OIDC single sign-on in the Rack API template.
---

# Create SSO

Trace the realm setup in bin/realm and identity operations in bin/directory. Map issuer, audience and claims to the local scope policy. Test expiry, missing MFA and revoked sessions with a disposable account. Keep worker boot independent of interactive authentication.
