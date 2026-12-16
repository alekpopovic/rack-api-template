# Billing

Run `bin/module install billing` and `bin/module doctor`. Restart both processes.
The profile sets BILLING_ENABLED. Configure STRIPE_API_KEY STRIPE_WEBHOOK_SECRET privately. Run make db-migrate before activation.

Run bin/billing report with integration gems to refresh the private recurring revenue snapshot for the Billing dashboard. Gross run rate uses active fixed monthly and yearly prices in minor units per currency before tax and discounts. Excluded counts cover unsupported line items and truncated subscriptions. Use bin/billing invoice-pdf TENANT INVOICE_ID for a protected local file containing the provider PDF link. Use the Stripe portal settings to control proration on plan changes.
