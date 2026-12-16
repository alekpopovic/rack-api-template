#!/usr/bin/env bash
set -eu
root=$PWD
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
cd "$work"
export PLUGIN_SIGNING_KEY=$work/key PLUGIN_VERIFY_KEY=$work/public
openssl genrsa -out key 2048 2>/dev/null
openssl rsa -in key -pubout -out public 2>/dev/null
for version in 1 2; do
  echo "RackApi::Plugins.register(:example) { |event| event.fetch(:status) + $version }" > example.rb
  "$root/bin/plugin" pack example "$version" example.rb
  "$root/bin/plugin" install example "$version" --apply
done
"$root/bin/plugin" rollback example --apply
grep -q '+ 1' config/plugins/example.rb
"$root/bin/plugin" remove example --apply
test ! -e config/plugins/example.rb
sed -i 's/status/modified/' plugins/example/2.json
if "$root/bin/plugin" install example 2 --apply; then exit 1; fi
