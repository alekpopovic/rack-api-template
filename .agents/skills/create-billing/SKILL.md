---
name: create-billing
description: Extend Stripe events and tenant plan handling in the Rack API template.
---

# Create Billing

Trace lib/rack_api/billing.rb through Settings#plan and the billing tables. Use synthetic signed events in spec/integrations/records_spec.rb. Test replay, older events, unknown customers and minor currency units. Keep plan changes behind verified provider events.
