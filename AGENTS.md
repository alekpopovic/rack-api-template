# Rack API template

## Working locally

- Use the Ruby version in `.ruby-version` and run commands from the repository root.
- Run `BUNDLE_FROZEN=true make setup` on a fresh checkout. It installs the locked gems
  and creates a private `.env` with generated secrets. Keep credentials out of output,
  commits, fixtures and logs. Document new settings in `.env.example` and `README.md`.
- For native development run `docker compose up -d redis` then `make dev` for Puma and
  Sidekiq. For a container-only setup use `./bin/setup --env-only` followed by
  `docker compose up -d --build`. Check `/health/live` for HTTP and `/health/ready` for Redis.
- Codex worktrees have separate environment files but share host ports. Check for running
  services before starting another stack on ports 3000 and 6379.

## Changing the API

- This is a Rack application using Action Controller. Start with `config.ru` and
  `lib/rack_api/application.rb` for middleware, routes and the optional dashboard.
  Edit `config/routes.rb` above the fallback and check the CORS method list when adding HTTP verbs.
- Follow the Zeitwerk roots in `config/boot.rb`. Controllers, contracts, services and
  jobs follow their directory namespaces. Versioned controllers live under `V1`. Files under `lib/rack_api/` use the `RackApi` namespace.
- Inherit from `ApplicationController` to keep API key checks. Health probes are public.
  Keep dashboard authentication and session handling isolated in `RackApi::Dashboard`.
- Follow `ExamplesController#validate` for JSON input. Pass `request.request_parameters`
  to a service, use a dry-validation contract and raise `RackApi::Errors::ValidationError`
  for invalid fields. Preserve the JSON errors array and request ID.
- Parse configuration in `RackApi::Settings`. Keep the worker bootable without HTTP
  credentials. Check `config/sidekiq.rb` and `config/sidekiq.yml` for scheduling and queues.
- Follow the existing Ruby style, two-space indentation and RuboCop Shopify rules.
  Preserve local edits and keep lockfile updates scoped to dependency work.

## Verification

- Run `make routes` and keep `docs/openapi.yaml` aligned with new endpoints.
- Add regression coverage for changed behavior. For request specs use `:http`,
  `settings_for`, `authorize_api` and `json_body` from `spec/spec_helper.rb`.
  Cover failed authentication and invalid input as well as success.
- Run a focused example with `bundle exec rspec spec/api_spec.rb:LINE` using its line
  number. Reproduce random-order failures with `bundle exec rspec --seed SEED`.
- Run `make check` for eager loading, RuboCop and RSpec. The suite runs without Redis.
- For image, boot, dashboard or worker integration changes run `make build && make smoke`
  with Docker. For dependency changes run `bundle exec bundle-audit check --update`.
  See `.github/workflows/test.yml` for the complete CI sequence.


## Extensions

- Read `docs/operations.md` before enabling optional integrations. Run
  `make integrations coverage` to exercise the adapter tests. Keep the core boot independent
  of optional gems, databases and external accounts.
- Use `bundle exec bin/generate` with a kind and snake_case name. Adapt generated examples
  to the actual contract. Keep client IDs stable during key rotation.
- `make benchmark` compares YJIT modes. `bin/load-image IMAGE` targets an isolated container.
  Use `make ci` for the complete verification sequence.
