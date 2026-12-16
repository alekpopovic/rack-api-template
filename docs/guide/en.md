# Rack API

[Modules](./modules) · [API routes](./api) · [Srpski](./sr/)

## First project

Run the installed CLI in an empty parent directory. The standard preset enables PostgreSQL and Sidekiq.

```sh
rack-api-template new sample --preset standard
cd sample
bin/module doctor
make up-db
curl --fail http://127.0.0.1:3000/health/ready
```

Open `/docs/console` on a trusted development origin to simulate account actions and run GraphQL queries after installing the corresponding modules. Never paste production keys into a public preview.

## Request path

```text
Browser → Rack → Controller → Contract → Service → Repository
             ↓                                      ↓
         Telemetry                            PostgreSQL
                                                    ↓
Webhook ← Sidekiq ← Redis                    outbox_events
```

A tenant owns records and batch jobs. Each batch can depend on other batches through job_edges. Each outbox event has a separate history in delivery_attempts. Run `bundle exec bin/db diagram` against a disposable migrated database to generate the actual schema diagram.

## Deployment and recovery

Check `make deploy-check` with the intended Helm values and verify a backup before migration. If readiness fails, inspect Redis and PostgreSQL independently. Keep liveness independent of both. Use `bin/ci-status` to distinguish missing workflows from failed jobs. Check `bin/recovery status` for the age of the last restore.
