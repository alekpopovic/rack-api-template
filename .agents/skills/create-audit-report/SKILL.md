---
name: create-audit-report
description: Schedule a tenant audit export and chart in the Rack API template.
---

# Create Audit Report

Trace AuditReportJob from the admin form into Sidekiq and Redis. Use synthetic audit rows and a test queue. Compare plotted totals and CSV records. Check actor and tenant authorization, expiry and empty reports.
