---
name: create-subscription
description: Extend Stripe subscription handling in the Rack API template.
---

# Create Subscription

Follow modules/billing and bin/billing. Keep provider IDs scoped to the authenticated customer. Exercise duplicate and out-of-order events with signed test fixtures, including cancellation and failed renewal. Check invoice visibility and currency-specific monthly totals without contacting live customers.
