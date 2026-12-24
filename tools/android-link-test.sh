#!/usr/bin/env bash
# Boots an emulator and links the real app to this machine: first to a PC made of test pictures, which
# the phone views and controls, then to a viewer that sees and controls the phone and stays linked to it
# while its screen is off. $1 is what lets it be controlled: `service` for the one of the APK that is
# installed with adb, `shizuku` for what the others use.
set -euo pipefail
define=()
[ "${1:-service}" = shizuku ] || define=(--dart-define=CONTROLLABLE=true)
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
(cd apps/zero_link && flutter build apk --debug --target-platform android-x64 -t integration_test/link_test.dart "${define[@]}")
if [ "${1:-service}" = shizuku ]; then
  curl -fsSL --retry 5 -o shizuku.apk https://github.com/RikkaApps/Shizuku/releases/download/v13.6.0/shizuku-v13.6.0.r1086.2650830c-release.apk
  echo "6e273ab0e991c4e79bc8b1bbb9b9dd739ccac1a8712a541a214078886b7b790f  shizuku.apk" | sha256sum -c -
  "$adb" install shizuku.apk
fi
"${pc[@]}" -- --ignored --nocapture the_pc_of_the_phone_test > host.log 2>&1 &
host=$!
"${pc[@]}" -- --ignored --nocapture the_viewer_of_the_phone_test > viewer.log 2>&1 &
viewer=$!
until grep -q /pair/ host.log && grep -q /pair/ viewer.log; do sleep 1; done

# What the owner would allow by hand. Again and again, because Android forgets it when Flutter
# installs or stops the app. Without the accessibility service nothing but the app's own service keeps
# it alive, so that goes before the app is left.
app=net.yumistack.zerolink code=io.github.theexd.zerolink
# Shizuku reads who may use it when it starts, so it starts again once the app is there.
until grep -q LEAVE viewer.log; do
  if [ "${1:-service}" = shizuku ]; then
    "$adb" shell "pm grant $app android.permission.POST_NOTIFICATIONS
      appops set $app PROJECT_MEDIA allow
      settings put global hide_error_dialogs 1
      may=moe.shizuku.manager.permission.API_V23
      if pm path $app && ! dumpsys package $app | grep -q \"\$may: granted=true\"
      then pm grant $app \$may && \$(dirname \$(pm path moe.shizuku.privileged.api | cut -d: -f2))/lib/x86_64/libshizuku.so; fi"
  else "$adb" shell "pm grant $app android.permission.POST_NOTIFICATIONS
    appops set $app PROJECT_MEDIA allow
    if dumpsys accessibility | grep -q 'Crashed services:{{'
    then settings delete secure enabled_accessibility_services
    else settings put secure enabled_accessibility_services $app/$code.ControlService; fi
    settings put secure accessibility_enabled 1
    settings put global hide_error_dialogs 1"; fi
  sleep 1
done > /dev/null 2>&1 && "$adb" shell "settings delete secure enabled_accessibility_services
  input keyevent HOME; sleep 2; input keyevent SLEEP; dumpsys deviceidle enable; dumpsys deviceidle force-idle; sleep 50
  dumpsys deviceidle unforce; input keyevent WAKEUP; wm dismiss-keyguard; am start -n $app/$code.MainActivity" &

# It is at times without a network long after it started.
online() { [[ $("$adb" shell dumpsys connectivity) == *'Active default network: '[0-9]* ]]; }
for _ in {1..60}; do online && break; sleep 2; done
online || { "$adb" shell dumpsys connectivity; echo "The emulator has no network"; exit 1; }

# The emulator reaches this machine at 10.0.2.2.
uri() { grep -om1 'https://[^ ]*/pair/[^ ]*' "$1" | sed -E 's/#h=[^&]*/#h=10.0.2.2/' | tr -d '\n' | xxd -p | tr -d '\n'; }
host_uri=$(uri host.log) viewer_uri=$(uri viewer.log)
(cd apps/zero_link && ../../tools/emulator-flutter-test.sh integration_test/link_test.dart "${define[@]}" \
  --dart-define=PAIRING_URI_HEX="$host_uri" --dart-define=VIEWER_URI_HEX="$viewer_uri") || { cat host.log viewer.log; tail -20 emulator.log; "$adb" devices; "$adb" logcat -d -s flutter -t 200; exit 1; }
wait $host || { cat host.log; exit 1; }
wait $viewer || { cat viewer.log; exit 1; }
apps/zero_link/packages/zl_video/tool/emulator_test.sh
