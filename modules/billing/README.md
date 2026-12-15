# Billing

Run `bin/module install billing` and `bin/module doctor`. Restart both processes.
The profile sets BILLING_ENABLED. Configure STRIPE_API_KEY STRIPE_WEBHOOK_SECRET privately. Run make db-migrate before activation.
