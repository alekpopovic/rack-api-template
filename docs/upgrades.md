# Upgrading a generated application

## Rehearse on a branch

Record the original template commit, fetch the reviewed replacement into a local remote-tracking ref and start with a clean working tree. Make a database backup and exercise restore on an isolated instance. Compare the release notes, required Ruby, lockfile, environment samples and migrations before rollout.

    git switch -c maintenance/template
    bin/upgrade-template "$OLD_TEMPLATE" "$NEW_TEMPLATE"
    bin/upgrade-template "$OLD_TEMPLATE" "$NEW_TEMPLATE" --apply
    git diff --cached --stat
    BUNDLE_FROZEN=true make setup
    make check test-contract deploy-check

The first invocation checks a three-way patch. The second stages changes only after preflight. If local changes conflict, port the affected files manually. Review CI, agent instructions, CLI packaging and deployment secrets separately because the application patch excludes those paths. Never apply a patch from an untrusted ref.

## Moving from 2.0

Use the locked integration bundle. Check migration numbers for collisions with generated resources. Apply migrations 007 and 008 with the old application still available. Test API reads and key rotation in staging. Existing keys retain role-wide scopes. Narrow them as needed. Verify replica schema catch-up before enabling replica routing. The v3 cache namespace warms on demand. Keep encrypted fields disabled until an offline conversion has been tested. Roll the application back to the prior image before considering any schema reversal. Never roll back scopes while restricted keys are active.

## Operational checks

Use make test-cluster to exercise leases, reads and invalidation on three isolated cache nodes. Run make test-failover to rehearse Sentinel promotion separately. Use the Attempts page in the dashboard to check delivery history by event ID. Use make test-browser after significant UI changes and bin/test-upgrade to check patch conflict handling.

## Application modules

Keep optional adapters in the integrations group. Use config/plugins for trusted, synchronous observers. Each Ruby file loads once at boot. An observer receives an immutable status and duration event. Keep callbacks short, enqueue expensive work and avoid sensitive payloads. Exceptions log the plugin name and class. Remove the file and restart to disable it.

    RackApi::Plugins.register(:slow_requests) do |event|
      RackApi.logger.warn(event: "slow_response", **event) if event[:duration_ms] > 500
    end

## Local exercises

Run make platform, make platform-check and make generate-client. Use make platform-token to renew the private headers. Run ruby examples/inventory.rb to change a product stock level. Run ruby examples/subscription.rb to change a subscription with a version check. Run python3 -B -m examples.jobs for asynchronous job progress. Use the integration bundle with examples/object_store.rb to verify a private S3 object round trip in a disposable bucket.

## Versioned modules

Use `bin/module vendor NAME HTTPS_URL FULL_SHA` for a reviewed standalone repository with module.json at its root. Use `upgrade` with the same arguments for a clean tracked module. Back up ignored files outside the module first. Review as executable Ruby before `install NAME`. Declare version and versions (dependency name to RubyGems requirement). Run `bin/module validate`, `dependencies NAME`, `export` and `doctor`. For extra gems run `bin/module bundle`, export BUNDLE_GEMFILE=Gemfile.modules and bundle install locally. Refresh the generated file after changes. The stock image uses the core lockfile. Enabled routes.rb runs before fallback, migrations/ has an independent forward-only schema table on bin/db migrate, and bin/module test runs enabled spec trees. Disabling preserves data.

Use `bin/module versions` for code versions and pin compatible dependency ranges in each manifest's `versions` map. Reinstall a reviewed earlier commit with `bin/module upgrade NAME HTTPS_URL FULL_SHA` from a clean tree. Stop writes and back up data first. Preview an independent schema step with `bundle exec bin/db module-migrate jobs` or `bundle exec bin/db module-rollback jobs`. Append `--apply` to run it. Reverse migrations before removing their code. Rollback may drop data. Keep other modules enabled and check their version requirements.

Generated applications record `.template-revision`. Fetch a reviewed template ref locally, then preview with `bin/upgrade-template REF`. Use `--apply` to stage both the merge and updated revision. Conflicts are reported from a temporary Git index. Review skipped slim paths separately.

For the full Pages archive, run `ruby bin/archive-guides` in a complete template Git checkout after building guides. Browse `/guide/` under the site root to compare operations, download schemas and open the matching historical README.

### Version 2 record API

Switch record URLs from `/api/v1/records` to `/api/v2/records`. Both serve the same tenant data and use the same permissions and concurrency tokens. Finish pending idempotent retries on their original URL. Only v1 advertises the configured V1_DEPRECATION and V1_SUNSET dates. Other resources retain their current paths.
