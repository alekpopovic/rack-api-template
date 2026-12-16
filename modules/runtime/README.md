# Runtime configuration

Install runtime. Pipe a complete JSON snapshot such as {"flag_beta":25,"cache_ttl":45} to bin/runtime demo publish. Inspect history, diff 1 and rollback 1. Redis retains 100 revisions per environment, app and tenant. Resources checks plan overrides first, then experiment allocation. Use RackApi::Runtime.new(tenant).variant("beta", user_id) for stable user cohorts. Keep secrets outside snapshots. Reuse a RackApi::Runtime::Vault.new(path) reader for KV v2 values. Its fetch refreshes on demand every minute via the authenticated Vault CLI. Existing startup credentials still require restart.

Publish runtime rules with `bin/runtime TENANT publish` and JSON such as `{"flag_beta":{"percent":25,"segments":["pro"],"starts":"2027-01-01T00:00:00Z","ends":"2027-02-01T00:00:00Z"}}`. Pass server-derived segments into `enabled?(:beta, segments: ["pro"])`. The end time is exclusive. Numeric rollout percentages still work.
