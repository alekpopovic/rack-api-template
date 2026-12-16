#!/usr/bin/env bash
set -eu
dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
export BUNDLE_GEMFILE="$PWD/Gemfile"
cp -r bin config api contracts services jobs repositories lib docs db spec "$dir"
cd "$dir"
echo '[{"name":"authors","fields":[{"name":"name","type":"string","index":true}]},{"name":"books","fields":[{"name":"writer_id","type":"authors","index":true}]}]' >config/design.json
bundle exec bin/design >/dev/null
grep -q idx_authors db/migrations/*_authors.rb
grep -q 'foreign_key .*:authors' db/migrations/*_books.rb
if bundle exec bin/design >/dev/null 2>&1; then exit 1; fi
bundle exec rspec -r ./spec/spec_helper spec/requests/{authors,books}_spec.rb spec/services/{authors,books}/create_spec.rb
