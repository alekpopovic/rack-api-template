#!/usr/bin/env bash
set -eu
dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
export BUNDLE_GEMFILE="$PWD/Gemfile"
cp -r bin config api contracts services jobs repositories lib docs db spec "$dir"
cd "$dir"
echo '[{"name":"authors","fields":[{"name":"name","type":"string","index":true}]},{"name":"books","fields":[{"name":"writer_id","type":"authors","index":true},{"name":"genre","type":"enum","values":["fiction","poetry"],"default":"fiction"},{"name":"details","type":"json","rules":{"required":["pages"],"properties":{"pages":{"type":"integer","minimum":1}}}},{"name":"code","type":"uuid","required":false,"unique":true}]}]' >config/design.json
bundle exec bin/design >/dev/null
test -s frontend/app.js
bundle exec bin/demo-data 2 >demo.jsonl
ruby -rjson -e 'rows = File.readlines("demo.jsonl").map { |s| JSON.parse(s) }
  abort unless rows.size == 4 && rows.last.dig("payload", "writer_id") == rows[1]["external_id"]'
RACK_ENV=test bundle exec ruby -r ./config/boot -e '
  service = Books::Create.new(nil)
  input = {"external_id"=>"book", "payload"=>{"writer_id"=>"writer", "details"=>{"pages"=>1}}}
  service.validate(input)
  abort unless input["payload"]["genre"] == "fiction"
  input["payload"]["details"]["pages"] = 0
  begin
    service.validate(input)
    abort "nested constraint ignored"
  rescue RackApi::Errors::ValidationError
  end'
grep -q idx_authors db/migrations/*_authors.rb
grep -q 'foreign_key .*:authors' db/migrations/*_books.rb
if bundle exec bin/design >/dev/null 2>&1; then exit 1; fi
bundle exec rspec -r ./spec/spec_helper spec/requests/{authors,books}_spec.rb spec/services/{authors,books}/create_spec.rb
