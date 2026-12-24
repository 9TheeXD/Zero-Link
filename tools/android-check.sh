#!/usr/bin/env bash
# What the three Android files in $1 may and may not have, and that they can update each other.
set -euo pipefail
cd "$1"
tools=$(printf '%s\n' "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
plain=$(echo *-Android.apk) control=$(echo *-Android-Control.apk) play=$(echo GooglePlay-*.aab)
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
  has "$app" ShizukuProvider
  hasnt "$app" _SMS
  # The privacy policy says that nobody is told how the app is used.
  hasnt "$app" TransportBackendDiscovery
done
# Google Play Protect stops people from installing an app with one of these from a browser or a file
# manager. Google Play wants the first only in what helps people with disabilities.
has "$control" BIND_ACCESSIBILITY_SERVICE
hasnt "$plain" BIND_ACCESSIBILITY_SERVICE
hasnt "$play" BIND_ACCESSIBILITY_SERVICE
has "$control" BIND_NOTIFICATION_LISTENER_SERVICE
hasnt "$plain" BIND_NOTIFICATION_LISTENER_SERVICE
# Google Play allows no app to update itself.
for part in REQUEST_INSTALL_PACKAGES UpdateProvider; do
  has "$plain" "$part"
  has "$control" "$part"
  hasnt "$play" "$part"
done

# Nor may the one for Google Play say or know anything of that. What the others have proves that this finds it.
python3 -I - "$plain" "$control" "$play" <<'END'
import re, sys, zipfile

SERVICE = ["accessibility service", "การช่วยเหลือพิเศษ", "android.settings.ACCESSIBILITY_SETTINGS", "ControlService"]
UPDATES = ["9TheeXD", "9theexd", "github.com/nefarius", "-Android.apk", "package-archive"]


def found(path):
    """Which of these any file in it has, as Dart, Java or a resource writes it."""
    with zipfile.ZipFile(path) as app:
        files = [(name, app.read(name)) for name in app.namelist()]
    return {
        text: name
        for text in SERVICE + UPDATES + ["Android-Control", ".apk"]
        for name, data in files
        # Google's own library for its services names such files, too, and the core still reads the QR
        # codes of version 0.0.1, but opens none.
        if not (text == ".apk" and name.endswith(".dex"))
        and not (text == "9theexd" and "librust_lib_zero_link.so" in name)
        and any(text.encode(code) in data for code in ("utf-8", "utf-16-le"))
    }


plain, control, play = map(found, sys.argv[1:])
wrong = [f"{sys.argv[2]} lacks {text}" for text in SERVICE if text not in control]
wrong += [f"{sys.argv[1]} lacks {text}" for text in UPDATES if text not in plain]
wrong += [f"{sys.argv[1]} has {text} in {plain[text]}" for text in SERVICE if text in plain]
wrong += [f"{sys.argv[3]} has {text} in {name}" for text, name in play.items()]
sys.exit("\n".join(f"::error::{line}" for line in wrong) or None)
END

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
