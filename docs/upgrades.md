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
