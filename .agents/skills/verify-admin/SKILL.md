---
name: verify-admin
description: Verify changes to operator authentication, dashboards, streams and administrative actions in this Rack template.
---
Exercise RackApi::Admin with the isolated PostgreSQL tests in spec/integrations/records_spec.rb.
Check unauthenticated requests, CSRF rejection and read-only access before exercising a write with disposable data.
For OIDC require an allowlisted subject and MFA. Never include bearer tokens, cookies or issued secrets in test output.
In a browser check keyboard navigation, narrow screens, theme contrast and reconnecting live metrics.
Check CSV formula escaping and ensure exports omit CSRF tokens and key material.
