#!/usr/bin/env bash
set -euo pipefail
script=$(cd "$(dirname "$0")" && pwd)/next-version.sh
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
cd "$repo"
git init -q
commit() { git -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m "$1"; }
expect() {
  got=$("$script")
  [ "$got" = "$1" ] || { echo "FAIL: $2: want $1, got $got" >&2; exit 1; }
}

commit "feat: start";              expect 0.0.1 "first release"
git tag v0.0.1
commit "fix: a";                   expect 0.0.2 "fix"
commit "feat(net): b";             expect 0.1.0 "feature wins over fix"
commit "refactor!: c";             expect 0.1.0 "breaking before 1.0"
git tag v0.9.0; git tag v0.10.0;   git tag vnext
commit "update readme";            expect 0.10.1 "numeric order, stray tags ignored"
git tag v1.2.3
commit "fix(proto)!: d";           expect 2.0.0 "breaking after 1.0"
git tag v2.0.0
commit $'fix: e\n\nBREAKING CHANGE: f'; expect 3.0.0 "breaking footer"
echo ok
