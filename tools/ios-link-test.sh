#!/usr/bin/env bash
# What android-link-test.sh does, with an iPhone simulator. Needs a Mac with Xcode.
set -euo pipefail
pc=(cargo test --locked -p rust_lib_zero_link --lib)
"${pc[@]}" --no-run
trap 'kill $(jobs -p) 2>/dev/null' EXIT

phone=$(xcrun simctl list devices available | sed -nE 's/.*iPhone.*\(([0-9A-F-]{36})\).*/\1/p' | tail -1)
xcrun simctl bootstatus "$phone" -b

# Built ahead, because the pairing code lives for five minutes.
(cd apps/zero_link && flutter build ios --simulator --debug -t integration_test/link_test.dart)
"${pc[@]}" -- --ignored --nocapture the_pc_of_the_phone_test > host.log 2>&1 &
host=$!
until grep -q /pair/ host.log; do sleep 1; done

uri=$(grep -o 'https://[^ ]*/pair/[^ ]*' host.log | sed -E 's/#h=[^&]*/#h=127.0.0.1/')
(cd apps/zero_link && flutter test integration_test/link_test.dart -d "$phone" \
  --dart-define=PAIRING_URI_HEX="$(printf %s "$uri" | xxd -p | tr -d '\n')") || { cat host.log; exit 1; }
wait $host || { cat host.log; exit 1; }
