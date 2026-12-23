#!/usr/bin/env bash
# Puts the driver of the extra display into the folder $1, with our settings and its licence.
# github.com/VirtualDrivers/Virtual-Display-Driver, signed by SignPath Foundation.
set -euo pipefail
here=$(dirname "$0")/../packaging/windows/extra-display
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 5 --retry-all-errors -o "$work/driver.zip" \
  https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/25.7.23/VirtualDisplayDriver-x86.Driver.Only.zip
echo "e24210692b442b39af763536330ce78b423f19342b7a7792c26de3944e418b3a *$work/driver.zip" | sha256sum -c -
# Git for Windows has no unzip.
if command -v unzip > /dev/null; then unzip -q "$work/driver.zip" -d "$work"
else 7z x -bso0 -o"$work" "$work/driver.zip"; fi
mkdir -p "$1"
cp "$work"/VirtualDisplayDriver/{MttVDD.inf,MttVDD.dll,mttvdd.cat} "$here"/{vdd_settings.xml,LICENSE.txt} "$1"
