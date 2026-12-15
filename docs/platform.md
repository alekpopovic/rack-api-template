# Operations profile

## Run the complete environment

Install the pinned Ruby, Docker Compose v2, OpenSSL, flock, PostgreSQL 16 client
tools and AWS CLI v2. The last three support the local maintenance process.
Run these commands from the repository root.

```sh
BUNDLE_FROZEN=true make setup
make integrations platform
make platform-check
make status
```

The profile uses the Compose project `rackplatform`. Run a single instance per
host. Set `LOCAL_MODE=platform` in the private .env to select it with `make up`.
Keep .env, .env.platform and tmp/platform private. They contain development keys,
a local TLS certificate, database credentials and short-lived API headers.
Regenerate the local TLS pair after a year. Preserve the database credentials
while the volumes exist. Run `make clean` to stop this profile and its maintenance
loop. Data volumes survive shutdown.

| Address | Purpose |
|---|---|
| http://127.0.0.1:3000/admin | Operations panel. Use ADMIN_USERNAME and ADMIN_PASSWORD from .env.platform. |
| http://127.0.0.1:3000/docs | Interactive Swagger UI. Use the local JWT and API key. |
| http://127.0.0.1:3000/sidekiq | Worker dashboard with its own .env credentials. |
| http://127.0.0.1:3030 | Grafana with Prometheus, Loki and Tempo. |
| http://127.0.0.1:8081 | Adminer for the local database. |
| http://127.0.0.1:8025 | Mailpit inbox. |
| http://127.0.0.1:9001 | MinIO console. |
| http://127.0.0.1:5540 | RedisInsight. |

`make platform-token` writes headers valid for 15 minutes. Run
`curl -H @tmp/platform/headers http://127.0.0.1:3000/api/v1/records`.
The development issuer signs locally. Production can use OIDC discovery.
The hook container acknowledges HTTPS events inside the Compose network.
`make platform-check` creates, reads, soft deletes and purges one test record.
The replica is asynchronous, so a read can briefly return older data.

## Administration

Use TLS and restrict access to trusted operators. The sample reverse proxy blocks
/admin. ADMIN_ENABLED activates a dedicated Basic realm and an encrypted session.
Configure ADMIN_USERNAME, ADMIN_PASSWORD (at least 24 characters) and a distinct
ADMIN_SESSION_SECRET (at least 64 characters). ADMIN_WRITE grants all management
actions to this operator. The default is read only. These switches apply to the API.
MANAGED_KEYS enables database-backed keys, expiration, rotation and revocation.
Use the keys page to onboard a client by issuing its first key. Suspending a
client revokes its managed keys. Revoke environment keys in CLIENT_API_KEYS.

For JSON clients send an authenticated GET with Accept application/json to
`/admin/keys`, keep the session cookie and copy the returned csrf field into
X-CSRF-Token on POST. Use application/json with the same Basic credentials.
An issue response contains the new plaintext secret once. The database stores
the digest. Administrative data spans tenants. Actions are logged without bodies.

| Route | Accepted POST fields |
|---|---|
| /admin/keys | action issue, tenant and role (reader, editor or admin). Rotate and revoke take action rotate or revoke and id. |
| /admin/clients | action suspend and tenant. |
| /admin/jobs | action cancel or retry, tenant and id. |
| /admin/webhooks | action replay and id of a failed or delivered event. |
| /admin/flags | action flag, id and enabled as the string true or false. Global overrides precede Flipper. |
| /admin/cache | action invalidate, tenant and id of a named resource cache entry at version 1. |

The overview shows one hour of audited requests, server errors, job counts and
pool size. Audit accepts a tenant filter. History screens return at most 100 rows.
KEY_DAYS sets the managed key lifetime. Run `bin/rotate-key TENANT PRIVATE_FILE`
for a managed reader. It creates the private file, renews within seven days of
expiry and revokes the old key after replacing the file. ROTATE_NOW=1 forces renewal.
A missing, expired or mismatched existing grant requires operator review.
Set CLIENT_NETWORKS to a JSON map such as `{"shop":["192.0.2.0/24"]}`.
The check uses REMOTE_ADDR. Configure the trusted proxy accordingly.

OAUTH_CLIENT_CREDENTIALS requires MANAGED_KEYS. POST the form field
`grant_type=client_credentials` to `/oauth/token` with the managed key ID and
secret as HTTP Basic credentials. Use the returned opaque Bearer token alone
for ten minutes. Each call rechecks the key. When JWT_ENABLED is also enabled,
API-key requests still require a valid issuer JWT. Only enable this additional
grant for clients allowed to authenticate directly. The admin and token routes
are separate Rack applications. Their responses do not use the v1 envelope.

Load an operator-managed JSON secret with `bin/secret-run aws NAME COMMAND` or
`bin/secret-run vault PATH COMMAND` using AWS Secrets Manager or Vault KV v2.
The wrapper needs the corresponding authenticated CLI. It passes settings
listed in .env.example to the child process. Never put secret values in arguments.

## Storage and upgrades

Apply migrations 005 and 006 using the direct database connection before
starting the new processes. Keep old columns through the rolling update.
Migrations take an advisory lock per schema. Use short DB_LOCK_MS and retry
during contention. Build large indexes with CREATE INDEX CONCURRENTLY outside
the migration transaction. Upgrade tests exercise rollback and existing data.
Back up first. Rolling back the archive migration drops the archive partitions.

Set TENANT_RLS on API processes, run `make db-rls` for existing and newly
generated record tables, and connect as a non-owner role without BYPASSRLS.
The owner runs migrations and trusted cross-tenant workers. Use separate
credentials. The supplied PgBouncer profile routes reads and writes through
transaction pools. Configure READ_DATABASE_URL for GET and HEAD resource
queries. Leave it unset when immediate consistency is required. The example
streaming standby uses a local replication account. Monitor replication lag
and plan standby rebuilds after WAL expiry.

With a positive IDEMPOTENCY_TTL, DURABLE_IDEMPOTENCY stores receipts in the
same PostgreSQL transaction as database writes. Only database changes on the
same pool participate. Keep external effects in the outbox. The TTL must
cover the intended retry period. Treat stored responses as private data.

AUDIT_DAYS moves up to 500 old rows per maintenance run to monthly audit
partitions. RETENTION_DAYS moves delivered events to monthly outbox partitions
and deletes their attempt details. Both default to zero. The archives preserve
data until an operator removes partitions. Set a separate archival lifetime.
Run `make db-profile` to inspect sequential scans and review index candidates,
`make db-diagram` for Mermaid and `make db-warm` as the owner to fill Redis.

`bin/backup` uses a dedicated BACKUP_BUCKET and the prefix rack-backups/APP_NAME.
It downloads and compares each dump, restores it without networking in a fresh
Docker PostgreSQL instance and checks the schema and records. Only after
success does it delete matching objects older than BACKUP_DAYS (default 30).
The local watcher checks daily, maintains a demo reader and uses MinIO. Review
tmp/platform/maintenance.log. For other installations schedule bin/backup on
a host with PostgreSQL client tools, AWS CLI, Docker and dedicated credentials.
Use a separate backup location outside the database host for disaster recovery.

## Jobs, events and telemetry

Job submissions accept a zoned run_at, priority 0 through 9 (higher first)
and depends_on referencing a job owned by the same client. A failed or cancelled
parent fails the child. Retry the parent before the child. TENANT_BATCH_LIMIT
caps simultaneous chunk transactions per client. A stale running job triggers
another worker poll after ten minutes. GET /api/v1/jobs/{id}/events accepts
the jobs:read scope and streams up to ten progress events per connection.
Reconnect for more. Each stream occupies one Puma thread. The JSON routes keep
their original response shapes.

Subscribers can request version 2 in WEBHOOK_SUBSCRIPTIONS. It adds event_id
and occurred_at while keeping the version 1 fields. The delivery ID remains
stable for retries. OUTBOX_THREADS bounds parallel sends per dispatch and
the worker pool caps concurrency. WEBHOOK_CA_FILE supplies a local trust root.
HTTP_COMPRESSION enables gzip negotiation. LOCAL_CACHE_SIZE bounds the number
of immutable record versions per process. The database version lookup still
runs. If-None-Match accepts the record ETag. Lists already support cursors.

The dashboard estimates availability and error budget against a 99.9% target
over 30 days. Check monitoring retention, missing samples and tenant label
cardinality before using it for SLA reports. SLOW_SQL_MS controls slow-query
warnings. SQL_QUERY_BUDGET and repeated SELECT shapes indicate possible N+1
queries. Review the queries before changing indexes. OTEL_TRACES_EXPORTER=otlp
and OTEL_EXPORTER_OTLP_ENDPOINT send spans to Tempo. Use `make monitor` in the smaller development profiles to
follow logs into Loki. The full profile starts the log follower automatically. Supply both SLACK_WEBHOOK_URL and DISCORD_WEBHOOK_URL
in the shell before starting the profile to provision notification receivers.

## Delivery and templates

Run `make package`, install the local gem with
`gem install --local tmp/rack-api-template.gem` and run
`rack-api-template new billing-api --all`. Select individual options with
--postgres, --sidekiq, --jwt, --monitoring or --docker. Use a different
Compose project or stop other stacks before binding the development ports.
The .devcontainer directory supports Dev Containers and Codespaces.

```sh
make generate-crud NAME=products FIELDS="name:string price:decimal active:boolean category_id:references"
make generate-test NAME=products
make generate-client
make site
```

The CRUD generator creates missing referenced resources, factories, policies,
services, migrations, contracts, tests and OpenAPI paths. The composite foreign
key checks tenant and external ID. Create the referenced row first. Each
write publishes events when outbox delivery is enabled. Inspect generated
files in version control. The clients directory is regenerated, so keep
custom code elsewhere.
Run `make generate-client platform-token`, then `ruby examples/inventory.rb` or `python3 -m examples.jobs` to exercise the local API.
Ruby, Python and TypeScript expose operation maps
and a call method returning the native HTTP response. Set the Authorization
header for JWT calls. Set baseUrl, apiKey, id and version in Postman or Bruno.
`make check-clients` expects a running local API, Node, TypeScript and Python.

`make verify` runs CI, recovery, deployment validation, regression, type and
mutation checks. `make security` runs dependency and secret scans.
`make memory-check` checks retained Ruby objects after repeated requests.
`make regression BASE_REF=HEAD^` compares three runs per revision.
Pull requests run an isolated Compose preview and provide a documentation
artifact. Dispatch the documentation workflow on main to publish GitHub Pages
after enabling Pages with Actions. The static reference disables request
submission. Use the local Swagger UI for live calls.

Install KEDA and connect Prometheus before using `bin/deploy`. Specify
KUBE_CONTEXT, NAMESPACE and IMAGE explicitly. Provision the rack-api-env
Secret, scope the KEDA query to the deployment and use an integrations image
for migrations. KEDA_ENABLED=false uses CPU scaling. Helm automatically rolls
back failed workload updates. Schema changes require a separate rollback plan.
Image publication is manual and uses Cosign after push. Configure Docker Hub,
Pages and the Renovate app separately. Use `bin/release-info --tag` for the
next semantic version. Pushing a version tag creates a GitHub release.
