# Protocols

Install protocols and follow the module bundle instructions in docs/upgrades.md. Grant graph:create only to users allowed to read record identifiers. Open /docs and try POST /api/v1/graphql with {"query":"{ record(id: \"demo\") }"}. The response follows GraphQL conventions. Use the existing realtime subscription channel for change signals and refetch. Run bundle exec ruby modules/protocols/check.rb.

Run uv run modules/protocols/status.py for the loopback gRPC readiness bridge on 50051. It generates stubs at startup. Append --test for one ephemeral RPC.
