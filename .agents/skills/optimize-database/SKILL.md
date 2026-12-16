---
name: optimize-database
description: Diagnose PostgreSQL query and index performance in this Rack API template.
---

Start with Admin Tables, Locks, Queries and Indexes. Compare cumulative scan counts with the last reset and table growth. Correlate query IDs with code without recording SQL parameters.

Use RACK_ENV=test and an isolated DATABASE_URL for bundle exec bin/db explain. Measure row counts and query budget in spec/integrations/records_spec.rb before and after a change. Review index cost on writes.
