#!/usr/bin/env bash
# Prints the version the current HEAD would be released as. Rules: CLAUDE.md, "Versions".
set -euo pipefail

last=$(git tag --merged HEAD --list 'v*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1 || true)
if [ -z "$last" ]; then
  echo 0.0.1
  exit
fi

IFS=. read -r x y z <<<"${last#v}"
log=$(git log --format=%B "$last..HEAD")

breaking='^[a-z]+(\([^)]*\))?!:|^BREAKING CHANGE:'
feature='^feat(\([^)]*\))?:'
if grep -qE "$breaking" <<<"$log" && [ "$x" -gt 0 ]; then
  echo "$((x + 1)).0.0"
elif grep -qE "$breaking|$feature" <<<"$log"; then
  echo "$x.$((y + 1)).0"
else
  echo "$x.$y.$((z + 1))"
fi
