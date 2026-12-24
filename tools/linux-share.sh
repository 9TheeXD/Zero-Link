#!/usr/bin/env bash
# Puts what a Linux desktop needs to know about version $1 into the folder $2.
set -euo pipefail
version=$1 share=$2 id=net.yumistack.zerolink
cd "$(dirname "$0")/.."
install -Dm644 "packaging/linux/$id.desktop" -t "$share/applications"
install -Dm644 apps/zero_link/assets/icon/icon.png "$share/icons/hicolor/512x512/apps/$id.png"
install -Dm644 "packaging/linux/$id.metainfo.xml" -t "$share/metainfo"
sed -i "s|^  <releases>|&\n    <release version=\"$version\" date=\"$(date -u +%F)\">\n      <url type=\"details\">https://github.com/9TheeXD/Zero-Link/releases/tag/v$version</url>\n    </release>|" \
  "$share/metainfo/$id.metainfo.xml"
