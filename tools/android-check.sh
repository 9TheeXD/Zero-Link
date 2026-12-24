#!/usr/bin/env bash
# What the three Android files in $1 may and may not have, and that they can update each other.
set -euo pipefail
cd "$1"
tools=$(printf '%s\n' "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
plain=$(echo *-Android.apk) control=$(echo *-Android-Control.apk) play=$(echo *-Android-Play.aab)
fail() { echo "::error::$1"; exit 1; }

manifest() {
  case $1 in
    *.apk) "$tools/aapt2" dump xmltree --file AndroidManifest.xml "$1" ;;
    *.aab) unzip -p "$1" base/manifest/AndroidManifest.xml | strings ;;
  esac
}
has() { manifest "$1" > manifest.txt; grep -q "$2" manifest.txt || fail "$1 lacks $2"; }
hasnt() { manifest "$1" > manifest.txt; ! grep -q "$2" manifest.txt || fail "$1 has $2"; }

for app in "$plain" "$control" "$play"; do
  has "$app" net.yumistack.zerolink
  hasnt "$app" _SMS
  # The privacy policy says that nobody is told how the app is used.
  hasnt "$app" TransportBackendDiscovery
done
# Google Play Protect stops people from installing an app with these from a browser or a file manager.
for permission in BIND_ACCESSIBILITY_SERVICE BIND_NOTIFICATION_LISTENER_SERVICE; do
  hasnt "$plain" "$permission"
  has "$control" "$permission"
  has "$play" "$permission"
done
# Google Play allows no app to update itself.
for part in REQUEST_INSTALL_PACKAGES UpdateProvider; do
  has "$plain" "$part"
  has "$control" "$part"
  hasnt "$play" "$part"
done

for app in "$plain" "$control" "$play"; do
  unzip -qo "$app" '*.so' -d libraries
done
for library in $(find libraries -name '*.so' -path '*64*'); do
  # Phones with memory pages of 16 KB load no other.
  for align in $(readelf -lW "$library" | awk '$1 == "LOAD" { print $NF }'); do
    ((align >= 16384)) || fail "$library is not for pages of 16 KB"
  done
done
for abi in arm64-v8a x86_64; do
  for library in libapp.so libflutter.so librust_lib_zero_link.so; do
    [ -f "libraries/base/lib/$abi/$library" ] || fail "$play lacks $abi/$library"
  done
done
[ "$(ls libraries/base/lib | wc -l)" = 2 ] || fail "$play has more systems than were built"

key() { "$tools/apksigner" verify --print-certs "$1" | sed -n 's/.*SHA-256 digest: //p' | head -1; }
bundle=$(keytool -printcert -jarfile "$play" | sed -n 's/.*SHA256: //p' | head -1 | tr -d ':' | tr A-F a-f)
[ -n "$bundle" ] && [ "$bundle" = "$(key "$plain")" ] && [ "$bundle" = "$(key "$control")" ] ||
  fail "They have different keys"
rm -r libraries manifest.txt
echo "All three are as they should be."
