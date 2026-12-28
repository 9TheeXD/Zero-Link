#!/usr/bin/env bash
# Puts the driver of the extra display into the folder $1, with our settings and its licence.
# github.com/VirtualDrivers/Virtual-Display-Driver, signed by SignPath Foundation.
set -euo pipefail
here=$(dirname "$0")/../packaging/windows/extra-display
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 5 --retry-all-errors -o "$work/driver.zip" \
  https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/26.12.3/VirtualDisplayDriver-x64.Driver.Only.zip
echo "9238068c6288e05445381e7bfb111d71e1a554d44f5f9293d5156d181c83c066 *$work/driver.zip" | sha256sum -c -
# Git for Windows has no unzip.
if command -v unzip > /dev/null; then unzip -q "$work/driver.zip" -d "$work"
else 7z x -bso0 -o"$work" "$work/driver.zip"; fi
mkdir -p "$1"
cp "$work"/MttVDD.{inf,dll,cat} "$here"/{vdd_settings.xml,LICENSE.txt} "$1"
