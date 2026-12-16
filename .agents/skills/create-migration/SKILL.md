---
name: create-migration
description: Write and verify reversible Sequel migrations in this Rack API template.
---

Run bundle exec bin/generate migration NAME and check the highest number in db/migrations. Use additive changes compatible with active API and Sidekiq versions.

Run bin/check-migrations and bin/test-db spec/integrations/records_spec.rb. Extend the previous-schema example to assert retained tenant data after the upgrade. Use an isolated database for rollback.
