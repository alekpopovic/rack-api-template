# Changelog

## Unreleased

- Added the operations dashboard, managed keys, OAuth, durable write receipts,
  scheduled batches, job dependencies, SSE and versioned webhook payloads.
- Added the local replication and monitoring profile, backup drills, clients,
  template gem, CI previews, Helm rollback and queue scaling.
- Apply migrations 005 and 006 before rollout. Read the [upgrade guide](docs/platform.md).

## API 1.2.0

- Added local database, tools and priority worker profiles, project initialization
  and typed JSONB resource generation.
- Added client policies, optional OIDC discovery, audit history and a batch API.
- Added record recovery, SQL batching, versioned caching and webhook subscriptions.
- Added deployment templates, image scanning, SBOM and release automation.
- Added migration 004. Run it before enabling the new features.

## API 1.1.0

- Introduced optional tenant records, versioned writes and transactional webhooks.
- Added integration tests, metrics and resource generation.
