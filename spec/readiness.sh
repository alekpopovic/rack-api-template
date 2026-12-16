#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin" "$work/tmp"
cp bin/readiness "$work/bin"
cd "$work"
touch bin/{check,doctor,check-migrations}
export RACK_ENV=production
for stamp in invalid 2000-01-01T00:00:00Z 2999-01-01T00:00:00Z; do
  echo "$stamp" >tmp/recovery.log
  if bin/readiness --strict --json >report; then exit 1; fi
  ruby -rjson -e 'abort unless JSON.parse(File.read("report"))["score"] == 80'
done
date -u +%FT%TZ >>tmp/recovery.log
bin/readiness --strict
echo 'abort "sensitive"' >bin/doctor
bin/readiness --json >report 2>&1
! grep -q sensitive report
ruby -rjson -e 'abort unless JSON.parse(File.read("report"))["score"] == 80'
