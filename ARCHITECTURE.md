# Architecture

```mermaid
flowchart LR
  Client --> Puma
  Puma --> Rack
  Rack --> Traffic
  Traffic --> Controller
  Controller --> Contract
  Contract --> Service
  Service --> Repository
  Repository --> PostgreSQL
  Controller --> Cache[(Optional Redis cache)]
  Traffic --> Redis
  Sidekiq --> Redis
  Sidekiq --> PostgreSQL
  Sidekiq --> HTTPS[Webhook subscribers]
  Alloy --> Puma
  Alloy --> Prometheus
  Grafana --> Prometheus
```

The HTTP application and worker share boot configuration. The HTTP application
validates API keys and optional bearer claims before executing an action or
replaying an idempotent response. Authenticated client IDs define tenant
boundaries. The dashboard uses a separate Rack stack and session. Database
features use lazy process-local pools.

```mermaid
sequenceDiagram
  participant Client
  participant API
  participant DB as PostgreSQL
  participant Worker
  participant Hook as Subscriber
  Client->>API: Write with If-Match
  API->>DB: Lock row and check tenant and version
  API->>DB: Commit record and matching outbox rows
  API-->>Client: New ETag
  Worker->>DB: Claim one event for 60 seconds
  Worker->>Hook: Signed HTTPS request with stable ID
  Hook-->>Worker: Delivery result
  Worker->>DB: Store attempt and next delivery state
```

Each destination has its own delivery ID and retry history. Workers release
database locks before making network calls. An interrupted delivery can be
repeated. Receivers deduplicate by delivery ID. Batch jobs store a committed
offset per tenant. Each chunk locks one job row and updates its counters in the
same transaction, allowing another worker to resume after a crash.

## Operations profile

The application mounts the admin panel and the client credentials grant
separately from the v1 router. Admin authentication uses a dedicated Basic
realm and cookie. Browser and JSON writes both require a session CSRF token.
OAuth grants use a Redis token digest and recheck their PostgreSQL key on each
request. The public API checks the verified tenant before any replay.

```mermaid
flowchart LR
  Operator --> Admin
  Admin --> Primary
  API --> PgBouncer
  PgBouncer --> Primary
  PgBouncer --> Standby
  Primary -->|WAL| Standby
  Worker --> Primary
  Worker --> Hook
  API --> Tempo
  Worker --> Tempo
  Alloy --> Loki
  Alloy --> Prometheus
  Prometheus --> Grafana
  Loki --> Grafana
  Tempo --> Grafana
```

A durable request receipt and the record mutation commit on the same database
connection. Read requests can use a replica. The API sets the tenant inside
the resource transaction for row policies. The local worker and migration
processes use the database owner account to operate across tenants. Use
separate, appropriately scoped accounts when deploying.
