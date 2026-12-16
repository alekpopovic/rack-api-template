# Operating the Rack API

## Build an endpoint

Run generators from the root. The endpoint generator scaffolds a validation POST,
a contract, service, controller, test, route and OpenAPI operation. Adapt its
sample name field to the real input. Standalone generators create one file each.
Generators reject existing target files.

```sh
bundle exec bin/generate endpoint users
bundle exec bin/generate service users/create
bundle exec bin/generate job send_email
bundle exec bin/generate contract create_user
make routes docs check
```

Keep the existing example URLs stable. New v1 successes have `data` and
`meta.request_id`. The list example accepts pages from 1 to 1,000,000 and page
sizes from 1 to 100, with defaults of 1 and 25. Errors use the shared
`errors` array and `request_id`. The OpenAPI document covers application routes.
Dashboard, docs and metrics have separate access controls. `DOCS_ENABLED` defaults
to true in development only. Swagger UI loads pinned assets from jsDelivr with
integrity checks. The JSON schema works offline.

## Runtime switches

Configure the process environment or a development-only `.env`. Restart processes
after a change. Use different `APP_NAME` values or separate Redis databases for
independent apps. Use Redis 7.4 as in Compose.

| Setting | Default | Effect |
| --- | --- | --- |
| CLIENT_API_KEYS | `{}` | JSON object mapping client IDs to arrays of keys |
| RATE_LIMIT_IP | 0 | Requests per remote address in a 60-second window |
| RATE_LIMIT_CLIENT | 0 | Requests per authenticated client in a 60-second window |
| IDEMPOTENCY_TTL | 0 | Seconds to keep reservations and successful JSON responses |
| REQUEST_TIMEOUT_MS | 15000 | Cooperative request budget in milliseconds |
| REDIS_NETWORK_TIMEOUT, REDIS_POOL_TIMEOUT | 2 each | Seconds allowed for Redis I/O and pool checkout |
| METRICS_TOKEN | Empty | Enables bearer-protected metrics with a token of 32 or more characters |
| HELLO_CRON | `0 * * * * *` | Example schedule when ENABLE_EXAMPLE_JOBS is enabled |

A zero limit or TTL disables the feature. For key rotation set a named client
such as `{"billing":["<old-key>","<new-key>"]}` with real random keys of at least
32 characters. Deploy this to all instances, migrate clients, then remove the
old key and roll out again. Use the same ID throughout to share quotas. The
legacy key occupies the reserved `default` ID while configured. A single-instance
restart can interrupt service. Use rolling restarts for continuous availability.

Rate limiting uses atomic shared counters. The IP counter uses Rack REMOTE_ADDR.
Behind a proxy this can be a shared address. Apply per-user IP limits at the
trusted edge in that case. Health routes bypass these counters. Unavailable
Redis returns 503 for enabled controls. A 429 includes Retry-After in seconds.

For a retryable POST, PUT, PATCH or DELETE send an `Idempotency-Key` of 1–128 letters, digits or
`._:-`. Repeat the same method, path, client, verified JWT identity, query string and JSON field
order. Replays return `Idempotency-Replayed: true` with the current request ID.
A changed payload or active reservation returns 409. Validation failures allow
correction. An uncertain failure retains the reservation until expiry. Set TTL
longer than the maximum operation and expected retry period. Redis stores
successful JSON responses and a digest of the input. Only enable replay for
data suitable for Redis. Keep business uniqueness constraints for irreversible
writes, especially across crashes and expiration.

`RackApi::Deadline.remaining(request.env)` gives the remaining seconds or raises
an error mapped to 504. Use the remaining budget to cap external calls. The
middleware checks deadlines around authentication and limits. It cannot interrupt
running Ruby code. The example Nginx config applies a separate 15-second socket
read timeout, compresses larger JSON responses and excludes admin paths.

## Background work

Queues use weights of 6 for critical, 3 for default and 1 for low. ApplicationJob
retries transient failures with bounded exponential delay. ArgumentError marks
permanent failures. Job middleware propagates request IDs and optional trace
context and logs durations. Watch `job_dead` and `job_finished`. Use
`once(event_id)` for repeatable work. Its Redis lease lasts 60 seconds by default
and finished IDs stay for a day. Choose a lease longer than the work and keep
receiver-side deduplication for interrupted operations.

## Measure and monitor

- `make benchmark` runs a warmed Rack request benchmark with and without YJIT.
  Override `ITERATIONS` and `P95_MS` to adjust the 1,000 samples and 25 ms budget.
  `make profile` samples allocations. Inspect `tmp/profile-cpu.dump` and
  `tmp/profile-object.dump` with `bundle exec stackprof FILE`.
- `make load` targets the Compose development API and expects the legacy key.
  `bin/load-image rack-api:local` uses an isolated container with a temporary key.
  The k6 test runs five users for 15 seconds and checks HTTP latency and JSON.
- Tune WEB_CONCURRENCY to available CPUs and memory, then MIN_THREADS and MAX_THREADS
  under representative load. The client Redis pool allows MAX_THREADS plus two.
  Account for the worker pool separately. Compare p95, memory and queue latency.
- Run `make monitor` to use the configured `METRICS_TOKEN` or a temporary random token.
  This starts Grafana at http://localhost:3030, Alloy, Prometheus, Loki and a
  local HTTP proxy at http://localhost:8080. Keep the foreground command running
  for log capture. In Grafana open Rack API or query `{job="rack-api"}` in Loki.
  Use Ctrl-C then `make down` to stop the stack. The example uses local viewer
  access, unencrypted local HTTP and disposable telemetry storage.
- Metrics add one Redis pipeline per observed request. HTTP buckets aggregate
  across processes sharing APP_NAME and Redis. GC and memory sample the serving
  process. Process values can vary between scrapes in a cluster.
- With the optional bundle, set `OTEL_EXPORTER_OTLP_ENDPOINT` to an OTLP HTTP
  collector and `SENTRY_DSN` for sanitized class and request ID reports.
  Configure alerts and retention in the chosen backend.

## Optional adapters

Install with `make integrations`, then export `BUNDLE_WITH=integrations` for
the relevant processes. For a production image use
`docker build --build-arg BUNDLE_WITH=integrations -t rack-api:extended .`.
These are explicit building blocks. The example API retains its API-key contract.

- Set DATABASE_URL to a PostgreSQL database and run `make migrate` to create
  the sample records table. Use `RackApi::Integrations::Records.connect` once
  per process after fork. Create a repository with `Records.new(db, tenant: id)`.
  Its `put(external_id, data)` and `fetch(external_id)` methods scope records
  to that tenant. Derive IDs from trusted identity context.
- `RackApi::Integrations::Identity.new.authorize!(authorization, :show?, record,
  policy: RecordPolicy)` verifies RS256 bearer JWTs against OIDC_PUBLIC_KEY_FILE,
  OIDC_ISSUER and OIDC_AUDIENCE. Supply a trusted PEM public key and rotate it
  with the issuer. The example requires sub, exp, tenant_id and records:read
  scope with a matching record tenant. Login, token issuance and key discovery
  belong to the identity provider.
- `RackApi::Integrations::Resources.new(tenant)` provides Redis `cache(key, ttl: 60)`
  with a block, Flipper `enabled?(feature)`, S3 `upload(io)` and
  `email(to:, subject:, body:)`. Choose a shared Flipper adapter for persistent
  flags. Configure S3_BUCKET, AWS_REGION and the AWS credential provider chain.
  Email creates a Mail message. Call `deliver!` only when delivery is intended.
  Set MAIL_FROM, SMTP_HOST, SMTP_PORT, SMTP_USERNAME and SMTP_PASSWORD.
- Set WEBHOOK_URL to a trusted HTTPS destination and WEBHOOK_SECRET to at least
  32 random bytes. Enqueue `WebhookJob.perform_async(event_id, payload)` for a
  JSON event. The receiver should verify the hexadecimal HMAC-SHA256 of the
  X-Timestamp, a period and the raw body, reject stale deliveries and deduplicate
  by event ID. Never put credentials in the job data.

## Record lifecycle

Install the optional bundle and expose `BUNDLE_WITH=integrations` to the
application and workers. Use the extended production image described above.
Set `DATABASE_URL` and run `make db-status`, then `make db-migrate`. The
second migration casts all existing payloads to JSONB. Check for invalid JSON,
plan for an exclusive table lock and back up existing data first. Rolling back
with `make db-rollback` reverts one migration. Downgrading past the outbox
drops delivery history. Removing record metadata loses soft deletes and versions.
`make db-seed` upserts one sample for tenant `demo`. `make db-reset` rolls all
migrations down, migrates again and seeds. Only run this on a disposable database.

Enable `RECORDS_ENABLED` after migrating. The pool is initialized lazily per
process. Set DB_POOL and WORKER_DB_POOL separately to fit the total connection budget. Readiness
includes PostgreSQL when any database feature is enabled. The response header
`X-Postgres-Status` reports `ok` or `unavailable`. Liveness remains independent.

- POST a JSON object with `external_id` and an object `payload`. IDs accept
  1–128 ASCII letters, digits, underscores and hyphens. Duplicate IDs return 409
  within a tenant, including soft-deleted IDs until cleanup.
- GET a collection with `?limit=25&sort=desc&q=keyboard`. Use `external_id`
  for exact filtering. Search matches literal text in the ID and JSONB text,
  ignoring case. Large collections may need application-specific search indexes.
  The default order is ascending insertion ID. Send `meta.next_cursor` as
  `cursor` with the same filters and sort order until it is null.
- GET a single record by its external ID. Send its quoted ETag in `If-Match`
  with PUT, PATCH or DELETE. Missing or malformed versions return 428. A stale
  version returns 412. PUT replaces the payload, PATCH merges top-level keys
  and DELETE hides the record and returns 204.
- POST `{"items":[{"external_id":"x","payload":{"color":"blue"}}]}` to
  `/api/v1/records/bulk/create`. Use `/bulk/update` under the same resource
  for full replacements, adding the integer `lock_version` to each item.
  One invalid or conflicting item rolls back every change and event.
- Set both v1 lifecycle timestamps to advertise retirement. The sunset must be
  later than deprecation. Headers do not disable routes.

## Outbox operations

With OUTBOX_ENABLED on the API and workers, every successful HTTP write stores
an event in the same transaction. Events carry resource, action, tenant, external
ID and version. Keep identifiers free of sensitive data. The low queue polls
every ten seconds for up to 25 events per job. A database lease expires after
60 seconds so interrupted deliveries can be retried. Receivers must deduplicate
event IDs. A successful delivery can be repeated after a worker crash.

Transient failures get up to eight retries with exponential delays and jitter.
The per-process webhook circuit opens after five transient failures and allows
a probe after 30 seconds. Most 4xx responses fail immediately. Inspect status
and attempt history with `bundle exec bin/db history [EVENT_ID]`. Use
`bundle exec bin/db replay EVENT_ID` to requeue a failed or delivered event
with its original ID. Replay is an explicit operator action. With positive
RETENTION_DAYS the scheduled daily cleanup permanently removes old soft-deleted
records, delivered events and their attempts. Pending and failed events remain.

## Dashboards and releases

Grafana includes route p95 and p99, active requests, pool size and SQL statements
per request. Route labels use the controller and action. SQL counts include
transaction statements. Active requests and pool sizes reflect the scraped process.
Provisioned Grafana alerts cover p95 above one second, queue delays above a minute
and more than one 5xx per second. Each condition must persist for two minutes.
Configure notification contact points separately.

The CI compatibility check runs oasdiff against the pull request base or previous
push. The route test compares documented operations against the application router,
excluding fallback and separately mounted admin paths. Release notes use commits
since the latest merged vX.Y.Z tag. The first version comes from OpenAPI. Later
versions use a major bump for breaking conventional commits, minor for `feat:`
and patch for other changes. Automatic image tags include a commit suffix to prevent overwriting earlier builds. The manual publish workflow writes the changelog to
its job summary. Maintain the corresponding Git tags when releasing.

## Client and user permissions

The original CLIENT_API_KEYS format still accepts arrays of raw keys. These
keys retain full access within the client tenant. For granular permissions,
replace an array entry with an object in the private environment. Substitute
a generated key for the placeholder and keep the client ID stable.

```json
{
  "billing": [
    {
      "id": "reader-2027",
      "key": "<generate a unique random key of at least 32 characters>",
      "role": "reader",
      "scopes": ["records:read", "jobs:read"],
      "expires_at": "2027-12-31T00:00:00Z",
      "revoked": false,
      "rate_limit": 60
    }
  ]
}
```

Both role and scope must allow an operation. Reader allows read. Editor adds
create, update, delete and cancel. Admin allows all actions including restore,
purge and retry. Omitted role and scopes grant admin and wildcard access.
Scope names use the plural controller and action, for example `jobs:retry`.
Index and show use read. Bulk operations use create or update. Revoke an entry
with `revoked`, deploy configuration to all processes and retain the same
tenant ID during rotation. Last-use reporting requires AUDIT_ENABLED and
migration 004. Run `make db-key-usage` for the latest recorded use by key ID.
Audit writes are best effort. Monitor `audit_write_failed` and apply your own
audit access and retention policy. The audit table excludes bodies and raw keys.

Use `CLIENT_LIMITS={"billing":120}` for a per-client override and
`ENDPOINT_LIMITS={"v1/records#bulk_create":10}` for an independent per-client
action budget. Zero disables a counter. The endpoint, key and client budgets
are cumulative. These counters use the Sidekiq Redis connection. For Sentinel,
set REDIS_SENTINELS to addresses such as `redis://s1:26379,redis://s2:26379`
and REDIS_URL to `redis://primary` for a master named primary.

With JWT_ENABLED the HTTP process requires RS256 issuer, audience, subject,
expiry, matching tenant_id and the requested permission in the space-separated
scope claim. Use a trusted HTTPS issuer. Discovery checks the issuer and uses
its JWKS endpoint, refreshes keys every five minutes and throttles unknown-key
refreshes to ten seconds. A configured public key file bypasses discovery.
JWT authentication runs before replay for API key requests. See the [platform guide](platform.md) for OAuth client credentials.

## Batch operations and recovery

Run `make db-migrate`, set JOBS_ENABLED on the API and worker and start Sidekiq.
POST `{"external_ids":["a","b"]}` to `/api/v1/jobs`. The example counts
matching active records for up to 5,000 IDs. It normalizes duplicates and
returns HTTP 202. Equivalent active requests for the same tenant share a job.
Poll GET `/api/v1/jobs/{id}` for state, total, progress, processed, matched,
attempts and transition history. Use POST on the `/cancel` or `/retry` suffix
with an empty JSON object. Cancellation takes effect between chunks. Only
failed batches can be retried. Unrelated tenants receive 404.

The low queue polls every five seconds. It uses PostgreSQL row locks with
SKIP LOCKED, commits 100 IDs at a time and resumes at the last committed
offset after interruption. Results reflect the records visible at each chunk.
To recover a dead infrastructure job, check the failure in the authenticated
Sidekiq dashboard and retry after correcting its cause. The public jobs API
controls only the tenant batches. It never accepts an arbitrary Ruby class.
The full development profile adds a worker reserved for critical jobs.

DELETE on a record returns the version of the soft-deleted row in ETag.
Pass that value in If-Match to POST `/api/v1/records/{id}/restore` or DELETE
`/api/v1/records/{id}/purge`. Purge permanently removes the row. Cleanup
deletes in groups of 500, including completed and cancelled batches after
RETENTION_DAYS. Job history cascades with the batch. Failed work stays available.

Use `make db-search-index` to install pg_trgm and build partial GIN indexes
concurrently on IDs and payload text. Run it again for newly generated tables.
The database role needs extension privileges or an administrator can preinstall
the extension. Migration runs take a PostgreSQL advisory lock. Concurrent runs
may need retrying. Set DB_STATEMENT_MS appropriately for long maintenance.
Use `make db-console`, `make db-analyze` and `make db-size` to inspect the database.

For backups install PostgreSQL client tools compatible with the server.
Run `make db-backup` with DATABASE_URL pointing at the source. The default
custom-format dump goes under tmp with private permissions. Copy it to protected
storage. To restore, provision a separate empty database, point DATABASE_URL
at it, export BACKUP_FILE and set CONFIRM_RESTORE to its exact database name.
Run `make db-restore` and verify the restored application's readiness and counts
before any traffic switch. Only use trusted dumps. The extended image check
exercises backup and restore in a disposable cluster.

## Event subscriptions and caching

Set OUTBOX_ENABLED and use identical WEBHOOK_SUBSCRIPTIONS on the API and
workers. Each key is a stable destination ID. Each value contains `tenant`,
`events`, `url`, `secret` and optionally `previous_secret`. Use HTTPS and
separate random secrets of at least 32 bytes. An empty subscription map uses
the original WEBHOOK_URL and WEBHOOK_SECRET for all tenants. Drain existing
events before switching delivery modes. Changing or removing a destination
affects undelivered messages. Never reuse a destination ID for another customer.

Record event names are `record.created`, `record.updated`, `record.deleted`,
`record.restored` and `record.purged`. Generated resources use the singular
resource name. Job events include `job.completed` and `job.failed`. The data
contains `schema_version` and `type`. Rotation adds X-Previous-Signature
alongside X-Signature. Remove the old secret after receivers switch. Retry-After
accepts seconds or HTTP dates with a one-day cap. The delivery circuit is per URL.
Run `bundle exec bin/webhook-test TENANT SUBSCRIPTION` only for a destination
authorized to receive a real test event. Use `default` in single-target mode.

A positive CACHE_TTL caches individual records under tenant, table, ID and
version. A version query makes previous versions unreachable immediately on
commit. The optional resources adapter also accepts `version:` and `stale:` on
`cache` and provides `invalidate`. One caller holds a 15-second refresh lease.
Other readers can use the stale value during refresh for up to 30 seconds by
default. Cold misses wait briefly before falling back to the source. Set
CACHE_REDIS_URL for a dedicated cache. The default shares the Sidekiq pool.
Monitor `rack_cache_total`, `rack_outbox_failed` and `rack_outbox_oldest_seconds`.

## Generating and shipping applications

```sh
bundle exec bin/generate resource products name:string price:decimal active:boolean
bundle exec bin/generate migration add_status_to_products
bundle exec bin/generate middleware request_signature
bundle exec bin/generate serializer invoice
bundle exec bin/generate policy invoice
bundle exec bin/generate event product_created
bundle exec bin/generate webhook product_created
```

Resource fields validate the JSONB payload and generate OpenAPI request schemas.
Supported types are string, integer, decimal (JSON number) and boolean. PATCH
accepts a subset. The migration generator recognizes add_FIELD_to_TABLE as a
nullable string column. Review the migration before running it. Standalone
middleware and event files require explicit wiring. The webhook generator
creates a delivery service and does not contact a destination.

Run `make parallel` for independent RSpec processes, `make typecheck` for
Steep checks of the policy signatures and `MUTANT_USAGE=opensource make mutation`
for Records::Create, Records::Delete, Examples::Validate and Batches::Submit. Use the appropriate Mutant usage
setting in derived projects. The extended image check runs a CRUD benchmark,
terminates a disposable worker, verifies recovery and restores a database dump.
`make scan` and `make sbom` use Trivy against IMAGE. CI uploads the CycloneDX
report. Pushing a vX.Y.Z tag triggers a GitHub release with generated notes.
Publishing a Docker image remains a separate manual operation.

For Kubernetes create a Secret named rack-api-env in the target namespace with
the runtime environment, including CLIENT_API_KEY and REDIS_URL. The static
manifest in ops/kubernetes.yaml is generated by Helm. Replace its example image
with a published tag before applying. Alternatively run `helm upgrade --install
rack-api ops/chart --set image=REGISTRY/IMAGE:TAG --wait` after reviewing the
rendered configuration. Set migrate=true for an integrations image with a
configured DATABASE_URL. CPU autoscaling requires the cluster metrics API.
The Service is internal. Supply your own TLS ingress. Rolling updates keep
ready replicas serving while new ones start. Use backward-compatible migrations.

For a VPS, install Kamal 2 and copy .kamal/secrets.example to .kamal/secrets.
Export the KAMAL_* variables from the README and provide CLIENT_API_KEY and
REDIS_URL through your secret manager. Configure DNS, SSH and an external Redis
instance. Review `kamal config` privately before running `kamal setup` on the
intended server. The example deploys the core API and worker. Add integration
build arguments, database variables and migration steps before enabling storage.

## Workflow plans

Drag parent IDs from Edges to the IDs field. For versioned definitions see spec/workflow_spec.rb. Quote the YAML key "on". Use RackApi::Workflow.new(yaml).ready(states: states, events: events, approvals: ids) for a dry run. Supply verified approvals and external events from the same tenant. Failure branches are explicit compensating batches. Within a locked transaction call dispatch with the tenant BatchRepository and persist returned node to job IDs alongside the workflow version. Include all submitted nodes in states before the next evaluation. Export with export.

## Local conversion

Use Python 3.11+ with uv. Run `bin/convert-records input.xlsx tmp/import --gui` for Tk column mapping or pass `--id code --payload attributes` for cron. Use trusted files only. Preview prints the first row to a private terminal. Input is CSV, JSON array, XML records, XLSX or Parquet with external_id and JSON object payload. Output defaults to JSON for bin/transfer. Use --format for other formats. Completed chunks are reused for the same source, mapping and format. Retain the whole output directory between retries. Review errors.csv and the progress count before uploading. Duplicate detection keeps identifiers in memory. Schedule conversion separately from the transfer worker.

## Incident review

Run make flamegraph for the local example endpoint. Pipe JSON log lines to `bin/incident 0.25 >tmp/incident.md` for an operator report with bounded error samples, trace IDs and observed SQL edges. Match operations to metrics by controller and action. The argument is the cost per busy hour. Estimates sum request time including concurrency. Process-wide allocation deltas include overlapping work. Use single concurrency to isolate an endpoint. Treat reports as private and review before sharing.

## Actions and release review

For missing push events compare git ls-remote with GitHub's branch SHA, then inspect the Actions run list filtered by SHA and event. Confirm workflow state, repository permissions, account usage and service status. The main test and image scan workflows also accept manual dispatch. Use bin/build-history with a read-only gh session to refresh Builds. PR previews stay on the runner. Preview and candidate artifacts expire after seven days.

Set repository variable RELEASE_PR=true only after allowing Actions to open PRs. The weekly proposal uses bin/release-info, never overwrites an existing release branch, and leaves tags and publication to maintainers. Run checks manually on bot-created branches if needed. Run make package and bin/check-package for isolated generator checks. The optional RubyGems publication job verifies the exact published version.

## Local retention

Schedule make housekeeping daily from the project root. Preview with bin/housekeeping. Only generated project ZIPs older than seven days in tmp/exports and rotated numeric log segments qualify. Compose uses bounded local logs. Monitor disk output at 80, 90 and 95 percent. Dedicated builder pruning targets 4 GB subject to age and active references.

## Database review and staging

Use BUNDLE_WITH=integrations bundle exec bin/db-review indexes. Inspect invalid builds and reset time before changing indexes. Preview online and append --apply for the concurrent active-record index outside a transaction. Confirm the index is valid and measure writes before retaining it. Use sample COUNT for deterministic JSONL or anonymize TENANT to preserve row counts and version distribution with fresh identifiers and entirely synthetic payloads. Archive partitions are created monthly by Archive.move. Configure standby writers only after arranging external promotion and fencing.

Run bin/ci-status [REF] to distinguish missing push runs from failed jobs on public repositories. The manual publish workflow builds AMD64 and ARM64 images and signs the combined digest after the native smoke test. Registry credentials and a manual dispatch are required.

## Progressive releases

Use ops/cloud-init.yaml for a dedicated Ubuntu VM and ops/hosts.yml with a rack_hosts Ansible inventory. Test with --check first. For Kubernetes provision Argo Rollouts and scrape pod-specific counters labelled namespace and rollout_hash. Shared Redis counters cannot distinguish revisions. Supply a revision-specific metrics source before opting in. Render ops/chart with rollout.strategy=blueGreen or canary. Start with a fresh release to avoid overlapping Deployment selectors. Blue-green requires manual promotion. Canary weights use replica ratios. Argo aborts failed analysis when errors reach 1% or samples are missing. Keep migrations backward compatible. Existing ops/argocd.yaml targets staging.
