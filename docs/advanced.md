# Advanced operations

## Release pipeline

The CI matrix tests Ruby 4.0.9 and 4.0.10 in isolated checkouts. The main job
uses .ruby-version and BuildKit caching. The release plan uses conventional
commits. Run bin/build-history with an authenticated GitHub CLI for a local
snapshot in /admin/builds. Configure RubyGems trusted publishing for release.yml,
the rubygems environment and the PUBLISH_GEM repository variable before tagging.
Publication requires the tag to match the packaged gem version.
