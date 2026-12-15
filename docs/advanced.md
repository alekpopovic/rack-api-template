# Advanced operations

## Release pipeline

The CI matrix tests Ruby 4.0.9 and 4.0.10 in isolated checkouts. The main job
uses .ruby-version and BuildKit caching. The release plan uses conventional
commits. Run bin/build-history with an authenticated GitHub CLI for a local
snapshot in /admin/builds. Configure RubyGems trusted publishing for release.yml,
the rubygems environment and the PUBLISH_GEM repository variable before tagging.
Publication requires the tag to match the packaged gem version.

## PostgreSQL

Send Prefer with value consistency=strong on GET after a write for primary reads.
The default replica falls back to primary on failed connection probes. The replay
metric reports unapplied received bytes and -1 for unknown lag. WRITER_CANDIDATES
is a comma-separated list of additional writer URLs. An HA manager must fence
the failed primary and promote a new one. Following disconnect or read-only
errors, the next request probes the candidates. Never retry uncertain writes
without an idempotency key. Use direct connections for migrations.
ARCHIVE_MONTHS defaults to zero. A positive value drops whole monthly archive
partitions older than the cutoff. bin/db anonymous-sample emits synthetic rows
matching a sample count and omits source identifiers and fields.

For S3 recovery install WAL-G on the database host, set WALG_S3_PREFIX and
configure the archive settings in ops/pitr/postgresql.conf. Schedule bin/pitr
backup with PGDATA set. On an isolated restore host, specify BASE_BACKUP and
RECOVERY_TIME in UTC and run bin/pitr restore with a new absolute path.
Inspect the restored configuration before starting on a private socket.
Verify the paused recovery target before promotion.

## Workflows

Migration 007 adds a tenant-scoped DAG. Supply parents as an array of existing
job IDs and on_parent as completed, failed or always. Each independent parent
can run in parallel. Jobs wait until all parents finish. Use /admin/jobs to pause
or resume, /admin/failed to inspect and retry failed batches, /admin/schedules
to set the live tenant concurrency and per-minute limit or edit recurring
single-record batches. The SSE stream includes progress, dependencies and ETA.
Sidekiq application exceptions remain accessible through the Dead tab.
