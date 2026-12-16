---
name: create-integration
description: Build optional adapters for external services in this Rack API template.
---

Check bin/generate integration and lib/rack_api/integrations for a matching adapter. Declare optional dependencies in Gemfile and configure timeouts, bounded retries and redacted errors.

Test provider responses and tenant boundaries using injected clients under spec/integrations. Document private settings in .env.example. Run make integrations coverage and audit dependency changes.

Run `.agents/skills/create-integration/scripts/check-streams` from the project root for real Redis and JetStream transport checks using disposable loopback containers. Test database deduplication separately with spec/integrations/records_spec.rb.
