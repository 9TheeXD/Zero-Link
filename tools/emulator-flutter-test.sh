#!/usr/bin/env bash
# `flutter test` on the emulator. adb at times drops it while the app starts, before any test ran.
# Only that is tried again, so a test that fails still fails.
set -uo pipefail
log=$(mktemp)
for try in 1 2 3; do
  flutter test -d emulator-5554 "$@" 2>&1 | tee "$log" && exit 0
  grep -qE 'Failed to start Dart Development Service|No supported devices found|no devices? .*found|Failed to load .*Service connection disposed' "$log" || exit 1
  echo "The emulator was lost, try $try"
  timeout 60 "$ANDROID_HOME/platform-tools/adb" wait-for-device
  sleep 10
done
exit 1
