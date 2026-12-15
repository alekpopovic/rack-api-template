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

For a retryable POST send an `Idempotency-Key` of 1–128 letters, digits or
`._:-`. Repeat the same path, client, authorization, query string and JSON field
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
