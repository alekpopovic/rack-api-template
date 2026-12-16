#!/usr/bin/env bash
set -eu
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
python3 - "$work" <<'PY'
import runpy,sys,pathlib
m=runpy.run_path("bin/project-builder")
params={k:[v[0]] for k,v in m["OPTIONS"].items()}
params.update(name=["sample"],feature=["auth","postgres"],ci=["github"])
pathlib.Path(sys.argv[1],"test.zip").write_bytes(m["build"](params))
PY
cd "$work"
unzip -q test.zip
cd sample
test ! -f .env && test ! -f tmp/platform/issuer.key || exit 1
bin/initialize-profile
test -s .env && test -s tmp/platform/issuer.key && test -s .github/workflows/test.yml
