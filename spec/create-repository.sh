#!/usr/bin/env bash
set -eu
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/bin"
cp bin/create-repository "$work/bin"
cd "$work"
echo '["new","demo"]' >bin/profile.json
touch .template-revision
git init -q
git add .
git -c user.name=test -c user.email=user@example.invalid commit -qm first
printf '%s\n' '#!/bin/sh' 'echo "$*" >>calls' >bin/gh
chmod +x bin/gh
export PATH="$work/bin:$PATH"
bin/create-repository
test ! -e calls
bin/create-repository --apply
grep -Fx 'repo create demo --private --source=. --remote=origin --push' calls
