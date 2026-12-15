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
