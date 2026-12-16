---
name: debug-database
description: Diagnose PostgreSQL pool and query issues in the Rack API template.
---

# Debug Database

Compare API and worker concurrency with pool capacity. Use bin/db-review against a test database and inspect lock waits and query plans with redacted parameters. Reproduce slow queries on representative data. Verify the result with bin/test-db and report any index write overhead.
