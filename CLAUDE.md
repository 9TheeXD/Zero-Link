# Zero-Link

Low-latency screen and control link between PC (Windows, Arch Linux) and mobile (Android, iOS). LAN/USB only for now.

## Layout

- `crates/core-proto`: wire messages. `crates/core-net`: identity, pairing, QUIC, mDNS. Add a crate only when there is code for it.
- `apps/zero_link`: Flutter app. `rust/src/api/link.rs` is the only Rust surface Dart sees; it forwards to `core-net`.
- Video frames never cross the FFI bridge. They go out as GPU texture handles.
- After changing `rust/src/api`, run `flutter_rust_bridge_codegen generate` (2.13.0) in `apps/zero_link` and commit the output.

## Versions

- `X.Y.Z`: X = breaks compatibility or a milestone, Y = new feature, Z = fix or small change. Everything `0.x` is Beta. The first release is `0.0.1`.
- Git tags are the source of truth. Every merge to `main` releases: CI picks the bump from the merged commits (`feat:` = Y, `!` or `BREAKING CHANGE` = X, anything else = Z), builds, tags, and publishes a GitHub Release. Do not edit version numbers by hand.
- While at `0.x`, a breaking change bumps Y. Going to `1.0.0` is a human decision.
- So write commit and PR titles as Conventional Commits.

## Rules

- No store accounts: Android ships as a sideloaded `.apk`, iOS as an unsigned `.ipa`, all from GitHub Releases.
- Everything from the network is untrusted until the peer's certificate fingerprint is pinned.
- Inbound UDP is allowed on Windows by a rule named `Zero-Link (<full exe path>)`: this program only, any profile (Windows calls most home networks Public), local subnet only.
- Drop video frames before the encoder, never after: later frames reference them.

## Link contract

- mDNS service `_zerolink._udp`, TXT `fp` = lowercase hex SHA-256 of the host certificate, `name` = device name. It is a hint only: `fp` must match a paired peer, and TLS proves it.
- Default UDP port 47800; a free port if that is taken.
- Pairing URI: `zerolink://pair?h=<ip,ip>&p=<port>&f=<fp>&t=<one-time token>&n=<name>`.
- Six digits (SPAKE2, bound to both certificate fingerprints, both sides confirm) pair devices without a camera. Three wrong tries lock the digits until the user asks for new ones. The QR token is separate.
- Desktop hosts, dials, advertises and browses (`mdns-sd` in Rust), so PCs link to each other. Mobile only dials, and browses with the OS service (`bonsoir` in Dart), because raw multicast on iOS needs an Apple entitlement and on Android a multicast lock.
