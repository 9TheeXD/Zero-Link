#!/usr/bin/env bash
# Runs integration_test/texture_test.dart in a throwaway app on the emulator that is running.
set -euo pipefail
package=$(cd "$(dirname "$0")/.." && pwd)
root=$(cd "$package/../../../.." && pwd)
app=$(mktemp -d)/zl_video_test
target=x86_64-linux-android
ndk=${ANDROID_NDK_HOME:-$(ls -d "$ANDROID_HOME"/ndk/* | tail -1)}

rustup target add "$target"
tools=$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin
export CC_x86_64_linux_android="$tools/${target}24-clang" AR_x86_64_linux_android="$tools/llvm-ar"
export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER=$CC_x86_64_linux_android
library=$(cd "$root" && cargo build --locked -p core-media --example rust_lib_zero_link --target "$target" \
  --message-format=json | grep -o '[^"]*/examples/librust_lib_zero_link.so' | head -1)

flutter create --empty --platforms android "$app"
mkdir -p "$app/integration_test" "$app/android/app/src/main/jniLibs/x86_64"
cp "$library" "$app/android/app/src/main/jniLibs/x86_64/"
cp "$package/integration_test/texture_test.dart" "$app/integration_test/"
cd "$app"
flutter pub add "zl_video:{path: $package}" 'dev:integration_test:{sdk: flutter}'
if [ "${1-}" = --build-only ]; then
  exec flutter build apk --debug --target-platform android-x64 -t integration_test/texture_test.dart
fi
"$root/tools/emulator-flutter-test.sh" integration_test/texture_test.dart \
  || { "$ANDROID_HOME/platform-tools/adb" logcat -d -t 400; exit 1; }
