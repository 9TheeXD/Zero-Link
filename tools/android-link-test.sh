#!/usr/bin/env bash
# Boots an emulator, links the real app code to `peer host` on this machine and plays video.
set -euo pipefail
sdk=$ANDROID_HOME/cmdline-tools/latest/bin
# avdmanager and the emulator otherwise disagree on where devices live.
export ANDROID_AVD_HOME=$HOME/.android/avd
mkdir -p "$ANDROID_AVD_HOME"
image='system-images;android-35;google_apis;x86_64'

cargo build --locked -p core-net --example peer
trap 'kill $(jobs -p) 2>/dev/null' EXIT

yes | "$sdk/sdkmanager" "$image" emulator platform-tools > /dev/null || true
echo no | "$sdk/avdmanager" create avd --force -n link -k "$image" > /dev/null
"$ANDROID_HOME/emulator/emulator" -avd link -no-window -no-audio -no-boot-anim -no-snapshot \
  -gpu swiftshader_indirect > emulator.log 2>&1 &
adb=$ANDROID_HOME/platform-tools/adb
booted() { [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; }
for _ in {1..150}; do booted && break; sleep 2; done
booted || { cat emulator.log; exit 1; }

# Built ahead, because the pairing code lives for five minutes.
(cd apps/zero_link && flutter build apk --debug --target-platform android-x64 -t integration_test/link_test.dart)
target/debug/examples/peer host "$(mktemp -d)" > host.log 2>&1 &
until grep -q zerolink:// host.log; do sleep 1; done

# The emulator reaches this machine at 10.0.2.2.
uri=$(grep -om1 'zerolink://[^ ]*' host.log | sed -E 's/h=[^&]*/h=10.0.2.2/')
link_test() {
  (cd apps/zero_link && flutter test integration_test/link_test.dart -d emulator-5554 \
    --dart-define=PAIRING_URI_HEX="$(printf %s "$uri" | xxd -p | tr -d '\n')")
}
# adb sometimes drops a fresh emulator once. The code works once, so this can't hide a failed link.
back() { timeout 60 "$adb" wait-for-device && sleep 10 && booted; }
link_test || { back && link_test; } || { cat host.log; tail -20 emulator.log; "$adb" devices; "$adb" logcat -d -s flutter -t 200; exit 1; }
cat host.log
apps/zero_link/packages/zl_video/tool/emulator_test.sh
