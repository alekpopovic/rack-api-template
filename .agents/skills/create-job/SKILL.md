---
name: create-job
description: Add a Sidekiq job or recurring task to the Rack API.
---

# Create Job

Use `bundle exec bin/generate job send_email`.
Select critical, default or low and set the retry budget.
Use a stable event ID for deduplication.
Pass JSON primitives and keep secrets out of job payloads.
Register cron jobs under config/sidekiq.yml.
Check worker boot without HTTP credentials and exercise retries in spec/jobs.
