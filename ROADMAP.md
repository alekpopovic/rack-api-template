# Roadmap

See the [prioritized development plan in Serbian](docs/roadmap.md) for upcoming work and acceptance checks.

The [operations profile](docs/platform.md) includes tenant-aware jobs, signed
events, queue-depth scaling, monthly archives and isolated recovery drills.
See [the changelog](CHANGELOG.md) for the changes in this version.

Before adopting the platform at production scale, measure replication lag,
provision backups outside the application host and test restore times with
representative data. Set retention policies for archived partitions and choose
queue thresholds based on observed throughput. Propose use cases through the
feature request form.
