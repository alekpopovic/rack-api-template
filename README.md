# [![Rack API template — Design your models. Generate a Ruby API.](branding/banner.svg)](https://www.alekpopovic.com/rack-api-template/builder/)

[![CI](https://github.com/alekpopovic/rack-api-template/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/alekpopovic/rack-api-template/actions/workflows/test.yml)
[![Image scan and SBOM](https://github.com/alekpopovic/rack-api-template/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/alekpopovic/rack-api-template/actions/workflows/security.yml)
[![Ruby 4](https://img.shields.io/badge/Ruby-4-BA1746)](.ruby-version)
[![Coverage floor 95%](https://img.shields.io/badge/coverage_floor-95%25-087858)](spec/spec_helper.rb)
[![MIT license](https://img.shields.io/badge/license-MIT-087858)](LICENSE)

**[Open the project builder ↗](https://www.alekpopovic.com/rack-api-template/builder/)** · [English guide](https://www.alekpopovic.com/rack-api-template/guide/2.0.0/) · [Vodič na srpskom](https://www.alekpopovic.com/rack-api-template/guide/2.0.0/sr/) · [Explore the API](https://www.alekpopovic.com/rack-api-template/playground.html)

Start with a Ruby API that handles authentication, JSON validation and background jobs. Design tables in the browser or import an OpenAPI model, then generate controllers, contracts, migrations, tests and a Vue 3 workspace you can edit in your own repository.

## Choose a starting point

| If you want to… | Start here |
| --- | --- |
| Design models visually | [Open the builder](https://www.alekpopovic.com/rack-api-template/builder/), pick a preset and download a ZIP. The archive is assembled in your browser. |
| Run the example API | [Start locally](#local-development) with Docker Compose. The core API uses Redis and runs without PostgreSQL. |
| Generate a project from the terminal | [Use the CLI](#generate-a-project) with one of eight presets. |
| Configure an existing app | Go straight to [configuration](REFERENCE.md#configuration), [operations](docs/operations.md) or [upgrades](docs/upgrades.md). |

## Local development

Install Git, Docker Compose and the Ruby version in [`.ruby-version`](.ruby-version). Run these commands in the parent directory where you want to clone the project.

```sh
git clone https://github.com/alekpopovic/rack-api-template.git
cd rack-api-template
./bin/setup --env-only
docker compose up -d --build
```

Once the containers start, check the process and its dependencies.

```sh
curl -fsS http://127.0.0.1:3000/health/live
curl -fsS http://127.0.0.1:3000/health/ready
```

The first endpoint checks the API process. The second checks Redis and, when enabled, PostgreSQL. If readiness returns `503`, inspect `docker compose ps` and `docker compose logs --tail 50 api`.

### Try a request

Setup generates a private `.env`. This example reads the local key and sends it through curl's standard input. Keep the key out of browser bundles and version control.

```sh
ruby -ne 'puts "Api-Key: #{$1}" if /^CLIENT_API_KEY=(.+)$/' .env |
  curl -fsS http://127.0.0.1:3000/examples/validate \
    -H @- -H 'Content-Type: application/json' \
    --data '{"email":"reader@example.com","password":"example-only"}'
```

```json
{"email":"reader@example.com","valid":true}
```

Stop the example stack with `docker compose down`. For native development, see [running Puma and Sidekiq locally](REFERENCE.md#local-development).

## Generate a project

From the template checkout, create a separate application with PostgreSQL and Sidekiq.

```sh
./cli/rack-api-template new catalog --preset standard
cd catalog
bin/module doctor
make up-db
```

| Preset | What it adds |
| --- | --- |
| `minimal` | Core API and Redis |
| `standard` | PostgreSQL and background jobs |
| `saas` | Authentication, billing, portal, admin and monitoring |
| `ecommerce` | Storage, search, billing and webhooks |
| `microservice` | PostgreSQL and monitoring |
| `realtime` | Workers and notifications |
| `ai` | Worker and local model configuration |
| `enterprise` | Portal, authentication, admin, storage and runtime controls |

Add `--slim` to omit unused modules. Review the generated `LOCAL_SETUP.md` for provider credentials and startup steps. [Compare presets and dependencies](REFERENCE.md#project-presets).

### From a diagram to a running API

In the [builder](https://www.alekpopovic.com/rack-api-template/builder/), choose **standard**, add `authors` and `books`, then connect books to authors. Download the ZIP, extract it and open a terminal in the project root.

```sh
bin/initialize-profile
BUNDLE_WITH=integrations bundle install
BUNDLE_WITH=integrations bundle exec bin/design
bundle exec bin/demo-data 3
make up-db
```

The generator writes routes, Ruby code, migrations and request specs. Demo data prints as JSON lines. To try the generated workspace, run `npm install` and `npm run dev` in `frontend/` with Node 22 or later. [Read the import and generation limits](REFERENCE.md#browser-builder).

## API

| Task | Entry point |
| --- | --- |
| Inspect endpoints and payloads | [OpenAPI contract](docs/openapi.yaml) · [Request and response examples](REFERENCE.md#api) |
| Store records by tenant | [PostgreSQL setup](REFERENCE.md#optional-postgresql-api) · [Record lifecycle](docs/operations.md#record-lifecycle) |
| Schedule and retry work | [Sidekiq jobs](REFERENCE.md#sidekiq-dashboard-and-jobs) · [Operator console](REFERENCE.md#operator-console) |
| Add authentication and permissions | [Client and user permissions](docs/operations.md#client-and-user-permissions) · [Identity module](modules/auth/README.md) |
| Monitor and deploy | [Platform guide](docs/platform.md) · [Readiness checks](REFERENCE.md#production-readiness) · [Recovery drills](REFERENCE.md#encrypted-recovery-drills) |

## Verification

Run these commands in the template checkout. The core suite runs without a live Redis server. Integration and image checks use Docker.

```sh
BUNDLE_FROZEN=true make setup
make check
make integrations coverage
make build && make smoke
```

[Full command reference](REFERENCE.md) · [Architecture](ARCHITECTURE.md) · [Contributing](CONTRIBUTING.md) · [Security policy](SECURITY.md)

---

[Roadmap](ROADMAP.md) · [Plan razvoja na srpskom](docs/roadmap.md) · [Changelog](CHANGELOG.md) · [Brand kit](branding/README.md) · [MIT license](LICENSE)
