---
name: verify-recovery
description: Verify Rack API migrations, recovery and failover in disposable databases.
---
Use bin/test-db with TEST_DATABASE_URL unset for a fresh PostgreSQL instance.
Exercise the previous schema, upgrade, rollback and migration replay with retained
tenant data. Use make check-extended for loss of Redis, the database and networking.
Keep drills separate from the active rackplatform volumes. A successful logical
restore verifies a different path from WAL replay. Record the recovery target,
the last visible transaction and elapsed recovery time for a PITR exercise.
