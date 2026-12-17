IMAGE ?= rack-api:local

.PHONY: help setup dev console test lint check build api jobs smoke
help:
	@echo "Targets: platform generate-crud generate-client db-profile db-diagram verify security regression setup dev console test lint lint-fix check build api jobs smoke integrations coverage audit routes docs benchmark profile load logs down migrate monitor ci db-create db-migrate db-rollback db-status db-reset db-seed doctor test-integration test-performance mutation breaking changelog"
	@echo "Profiles: init up up-db up-full status restart clean db-backup db-restore db-console db-size db-analyze db-search-index db-key-usage parallel typecheck build-extended check-extended scan sbom deploy-check"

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
	bin/check-migrations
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
	@bin/stack clean

migrate: db-migrate

monitor:
	@bundle exec ruby -rdotenv -rsecurerandom -e 'Dotenv.load; ENV["METRICS_TOKEN"] = SecureRandom.hex(32) if ENV["METRICS_TOKEN"].to_s.empty?; exec("bin/stack", "monitor")'
	@if [ "$$(cat tmp/stack-mode 2>/dev/null)" = platform ]; then tail -f log/compose.log; else docker compose logs -f --no-color --no-log-prefix api sidekiq > log/compose.log; fi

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
	RACK_ENV=test BUNDLE_WITH=mutation bundle exec mutant run --usage "$$MUTANT_USAGE" --integration rspec --integration-argument spec/services -r ./config/boot -j 2 'Records::Create#call' 'Batches::Submit#call' 'Examples::Validate#call' 'Records::Delete#call' 'Records::Update#call' 'ApplicationService.call' 'RecordPolicy#show?'

BASE_REF ?= HEAD^
breaking:
	@mkdir -p tmp
	@git show "$(BASE_REF):docs/openapi.yaml" > tmp/openapi-base.yaml
	go run github.com/oasdiff/oasdiff@v1.45.0 breaking tmp/openapi-base.yaml docs/openapi.yaml --fail-on ERR

changelog:
	@bin/release-info

.PHONY: up up-db up-full restart status clean db-backup db-restore db-console db-analyze db-size db-search-index db-key-usage
up up-db up-full:
	@./bin/setup --env-only
	@bin/stack $@

restart status clean:
	@bin/stack $@

db-backup db-restore db-console db-analyze db-size db-search-index db-key-usage:
	@BUNDLE_WITH=integrations bundle exec bin/db $(@:db-%=%)

.PHONY: parallel typecheck build-extended check-extended scan sbom deploy-check
parallel:
	bundle exec bin/parallel-tests

typecheck:
	BUNDLE_WITH=typing bundle install
	BUNDLE_WITH=typing bundle exec steep check -j 2

build-extended:
	docker build --build-arg BUNDLE_WITH=integrations --build-arg RUBY_VERSION="$$(cat .ruby-version)" -t "$(IMAGE)-extended" .

check-extended: build-extended
	bin/check-extended "$(IMAGE)-extended"

scan:
	trivy image --scanners vuln --severity HIGH,CRITICAL "$(IMAGE)"

sbom:
	@mkdir -p tmp
	trivy image --format cyclonedx -o tmp/sbom.cdx.json "$(IMAGE)"

deploy-check:
	bin/check-deploy
	@mkdir -p tmp
	helm lint ops/chart
	helm template rack-api ops/chart > tmp/rendered.yaml
	bin/compare-manifests ops/kubernetes.yaml tmp/rendered.yaml

.PHONY: init
init:
	bundle exec bin/init

.PHONY: platform platform-token platform-check platform-backup generate-resource generate-crud generate-test generate-client db-profile db-diagram db-rls db-warm regression security verify package

platform:
	@./bin/setup --env-only
	@bundle exec bin/platform
	@mkdir -p log && touch log/compose.log
	@bin/platform-compose build api
	@bin/platform-compose up -d --no-build --wait --wait-timeout 150
	@echo platform > tmp/stack-mode
	@touch tmp/platform/enabled
	@nohup bin/platform-watch </dev/null >>tmp/platform/maintenance.log 2>&1 &
	@nohup bin/platform-logs </dev/null >>tmp/platform/maintenance.log 2>&1 &
	@$(MAKE) platform-token

platform-token:
	@BUNDLE_WITH=integrations bundle exec bin/platform-task token

platform-check: platform-token
	@BUNDLE_WITH=integrations bundle exec bin/platform-task check

platform-backup:
	@bundle exec bin/platform-task backup

generate-resource generate-crud generate-test:
	@bundle exec bin/generate $(@:generate-%=%) "$(NAME)" $(FIELDS)

generate-client:
	@bundle exec bin/generate-client

db-profile db-diagram db-rls db-warm:
	@BUNDLE_WITH=integrations bundle exec bin/db $(@:db-%=%)

regression:
	@bundle exec bin/regression

security: audit
	trivy fs --scanners secret --skip-dirs tmp --skip-dirs .git --skip-files '.env*' --exit-code 1 .

verify: ci check-extended deploy-check parallel typecheck docs regression
	MUTANT_USAGE=opensource $(MAKE) mutation

package:
	@mkdir -p tmp
	gem build cli/rack-api-template.gemspec --output tmp/rack-api-template.gem

.PHONY: site
site: generate-client
	@bundle exec bin/site

.PHONY: memory-check check-clients
memory-check:
	@bundle exec bin/memory-check

check-clients:
	@bin/check-clients

.PHONY: doctor-full dashboard reset-dev seed-demo test-chaos test-contract test-load test-soak test-failover release-check
doctor-full: doctor
	@bundle check && bundle exec bin/check
	@docker compose config --quiet && docker info >/dev/null
	@command -v helm && command -v git

dashboard:
	@echo 'http://127.0.0.1:3000/admin/overview'
	@curl --max-time 4 --silent --output /dev/null --write-out 'HTTP %{http_code}\n' http://127.0.0.1:3000/admin/overview

reset-dev: db-reset
seed-demo: db-seed
test-chaos: check-extended test-failover
test-contract:
	bin/test-db spec/requests spec/integrations/records_spec.rb spec/generator_spec.rb

test-load: build
	bin/load-image "$(IMAGE)"

test-soak: build
	PROFILE=soak bin/load-image "$(IMAGE)"

test-failover:
	bin/test-failover

release-check: verify package site
	bin/test-upgrade

.PHONY: test-browser test-spike test-stress test-matrix
test-browser:
	npm install --no-audit --no-fund --ignore-scripts --prefix tmp/browser playwright-core@1.66.0
	NODE_PATH="$$PWD/tmp/browser/node_modules" node spec/browser/admin.cjs

test-spike test-stress: build
	PROFILE=$(@:test-%=%) bin/load-image "$(IMAGE)"

test-matrix: build
	@set -e; for workers in 1 2; do for jit in 0 1; do for gc in 1.5 1.8; do \
	  echo "workers=$$workers yjit=$$jit gc=$$gc"; \
	  WORKERS=$$workers YJIT=$$jit GC_FACTOR=$$gc bin/load-image "$(IMAGE)"; \
	done; done; done

.PHONY: test-cluster
test-cluster: build-extended
	bin/test-cluster "$(IMAGE)-extended"

.PHONY: test-versions test-flaky memory-soak
test-versions: build-extended
	@set -e; for pg in postgres:16.16-alpine postgres:17-alpine; do \
	  for redis in redis:7.4-alpine redis:8-alpine; do \
	    POSTGRES_TEST_IMAGE=$$pg REDIS_TEST_IMAGE=$$redis bin/check-extended "$(IMAGE)-extended"; \
	  done; done
test-flaky:
	bundle exec bin/flaky
memory-soak:
	MEMORY_SECONDS=7200 bundle exec bin/memory-check

.PHONY: disk-usage resource-report cleanup-preview cleanup-project
disk-usage resource-report cleanup-preview cleanup-project:
	bin/resources $@

.PHONY: flamegraph
flamegraph:
	PROFILE=cpu bundle exec bin/benchmark
	bundle exec stackprof tmp/profile-cpu.dump --d3-flamegraph > tmp/flamegraph.html

.PHONY: housekeeping
housekeeping:
	bin/housekeeping --apply

.PHONY: guide
guide:
	ruby bin/generate-client
	@mkdir -p tmp/press
	npm install --prefix tmp/press --no-fund --no-audit --ignore-scripts vitepress@1.6.4
	ruby bin/guide
	tmp/press/node_modules/.bin/vitepress build tmp/press/guide --outDir "$$PWD/tmp/site/guide/$$(ruby -ryaml -e 'puts YAML.safe_load_file("docs/openapi.yaml").dig("info","version")')"

.PHONY: builder
builder:
	npm ci --prefix web --ignore-scripts --no-audit --no-fund
	npm run --prefix web build
	bin/builder-assets

.PHONY: check-builder
check-builder: builder
	npm install --no-audit --no-fund --ignore-scripts --prefix tmp/browser playwright-core@1.66.0
	NODE_PATH="$$PWD/tmp/browser/node_modules" node spec/browser/builder.cjs
	bin/check-presets

.PHONY: readiness
readiness:
	bin/readiness

.PHONY: brand
brand:
	@mkdir -p tmp/site
	@ruby bin/check-brand
	@zip -q -X -FS tmp/site/rack-api-brand.zip branding/*.svg branding/*.png branding/README.md LICENSE
	@unzip -tq tmp/site/rack-api-brand.zip
