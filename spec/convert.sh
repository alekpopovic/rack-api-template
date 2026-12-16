#!/usr/bin/env bash
set -eu
dir=$(mktemp -d)
trap 'rm -r "$dir"' EXIT
echo '[{"external_id":"a","payload":{"ok":true}},{"external_id":"a","payload":{}},{}]' >"$dir/in.json"
for format in csv xml json xlsx parquet; do
  bin/convert-records "$dir/in.json" "$dir/out" --format "$format"
  grep -q duplicate "$dir"/out/*/errors.csv
  bin/convert-records "$dir"/out/*/000001."$format" "$dir/roundtrip"
  grep -q '"ok": true' "$dir"/roundtrip/*/*.json
done
