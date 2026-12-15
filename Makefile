IMAGE ?= rack-api:local

.PHONY: help setup dev console test lint check build api jobs smoke
help:
	@echo "Targets: setup dev console test lint lint-fix check build api jobs smoke integrations coverage audit routes docs benchmark profile load logs down migrate monitor ci db-create db-migrate db-rollback db-status db-reset db-seed doctor test-integration test-performance mutation breaking changelog"

setup:
	./bin/setup

dev:
	./bin/dev

console:
	bundle exec ./bin/console

test:
	bundle exec rspec

lint:
	bundle exec rubocop

check:
	bundle exec ./bin/check
	bundle exec rubocop
	bundle exec rspec

build:
	docker build --build-arg RUBY_VERSION="$$(cat .ruby-version)" -t "$(IMAGE)" .

api:
	docker compose up -d api

jobs:
	docker compose up -d sidekiq

smoke:
	bundle exec ./bin/smoke-image "$(IMAGE)"

.PHONY: lint-fix coverage audit routes docs benchmark profile load logs down ci integrations migrate monitor
lint-fix:
	bundle exec rubocop -a

integrations:
	BUNDLE_WITH=integrations bundle install

coverage:
	COVERAGE=1 bin/test-db

audit:
	bundle exec bundle-audit check --update

routes:
	bundle exec ./bin/routes

docs:
	bundle exec rspec spec/requests/v1_spec.rb

benchmark:
	bundle exec ruby --disable-yjit bin/benchmark
	bundle exec ruby --yjit bin/benchmark

profile:
	PROFILE=object bundle exec ruby bin/benchmark

load:
	docker compose run --rm k6

logs:
	docker compose logs -f api sidekiq

down:
	docker compose -f compose.yaml -f ops/compose.yaml down

migrate: db-migrate

monitor:
	@bundle exec ruby -rdotenv -rsecurerandom -e 'Dotenv.load; ENV["METRICS_TOKEN"] = SecureRandom.hex(32) if ENV["METRICS_TOKEN"].to_s.empty?; exec("docker", "compose", "-f", "compose.yaml", "-f", "ops/compose.yaml", "up", "-d", "grafana", "alloy", "proxy")'
	docker compose logs -f --no-color --no-log-prefix api sidekiq > log/compose.log

ci: check integrations coverage audit benchmark build
	$(MAKE) smoke
	./bin/load-image "$(IMAGE)"

.PHONY: db-create db-migrate db-rollback db-status db-reset db-seed doctor test-integration test-performance mutation breaking changelog
db-create db-migrate db-rollback db-status db-reset db-seed:
	@BUNDLE_WITH=integrations bundle exec bin/db $(@:db-%=%)

doctor:
	@bundle exec bin/doctor

test-integration:
	@bin/test-db spec/integrations

test-performance: benchmark
	./bin/load-image "$(IMAGE)"

mutation:
	@test -n "$$MUTANT_USAGE" || (echo "Set MUTANT_USAGE for your project"; exit 1)
	BUNDLE_WITH=mutation bundle install
	RACK_ENV=test BUNDLE_WITH=mutation bundle exec mutant run --usage "$$MUTANT_USAGE" --integration rspec --integration-argument spec/services/records_spec.rb -r ./config/boot -j 2 'Records::Create#call'

BASE_REF ?= HEAD^
breaking:
	@mkdir -p tmp
	@git show "$(BASE_REF):docs/openapi.yaml" > tmp/openapi-base.yaml
	go run github.com/oasdiff/oasdiff@v1.45.0 breaking tmp/openapi-base.yaml docs/openapi.yaml --fail-on ERR

changelog:
	@bin/release-info
