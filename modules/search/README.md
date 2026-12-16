# Identifier search

Install search, set MEILI_URL and MEILI_KEY privately, and run ReindexJob.perform_async(tenant, SecureRandom.uuid) after imports. Serialize rebuilds for each tenant. Meilisearch queues settings and batches, so wait for its task queue before switching reads. Only external IDs and their prefix facets leave PostgreSQL. Provide synonyms to rebuild as a hash.

Use RackApi::Search.new(tenant).suggest(query, ->(ids) { active_tenant_rows.where(id: ids).all }) { |q| repo.list(q: q, limit: 20) }. Always hydrate through the authorized active scope. Redis counters record successful searches and empty result counts.
