#!/usr/bin/env bash
# Boots an emulator, links the real app to a PC made of test pictures on this machine and
# plays video.
set -euo pipefail
sdk=$ANDROID_HOME/cmdline-tools/latest/bin
# avdmanager and the emulator otherwise disagree on where devices live.
export ANDROID_AVD_HOME=$HOME/.android/avd
mkdir -p "$ANDROID_AVD_HOME"
image='system-images;android-35;google_apis;x86_64'

pc=(cargo test --locked -p rust_lib_zero_link --lib)
"${pc[@]}" --no-run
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
"${pc[@]}" -- --ignored --nocapture the_pc_of_the_phone_test > host.log 2>&1 &
host=$!
until grep -q /pair/ host.log; do sleep 1; done

# The emulator reaches this machine at 10.0.2.2.
uri=$(grep -om1 'https://[^ ]*/pair/[^ ]*' host.log | sed -E 's/#h=[^&]*/#h=10.0.2.2/')
(cd apps/zero_link && ../../tools/emulator-flutter-test.sh integration_test/link_test.dart \
  --dart-define=PAIRING_URI_HEX="$(printf %s "$uri" | xxd -p | tr -d '\n')") || { cat host.log; tail -20 emulator.log; "$adb" devices; "$adb" logcat -d -s flutter -t 200; exit 1; }
wait $host || { cat host.log; exit 1; }
apps/zero_link/packages/zl_video/tool/emulator_test.sh
