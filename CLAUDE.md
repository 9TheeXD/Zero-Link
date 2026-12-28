# Zero Link

Low-latency screen and control link between any two devices: Windows, Arch Linux, Android, iOS, iPadOS. Devices pair in one local network. Paired ones also link over a USB cable, a VPN and, where the owner turned it on, the internet; the SSH client reaches any server.

## Layout

- `crates/core-proto`: wire messages. `crates/core-net`: identity, pairing, QUIC, mDNS. `crates/core-media`: capture, encode, decode. `crates/core-input`: input events and injection. `crates/core-ssh`: SSH, SFTP, forwarding, saved hosts, sessions. `crates/core-guard`: the Windows services for protected screens and for the driver of extra displays. `crates/core-system`: players, volumes, load and power of a computer, what it opens, and which program is in front. `crates/virtual-camera`: the library through which Windows 11 shows a phone as a camera. Add a crate only when there is code for it.
- `apps/zero_link`: Flutter app. `rust/src/api/` is the only Rust surface Dart sees: `link.rs` forwards to `core-net`, `screen.rs` to `src/screen.rs`, `share.rs` to `src/share.rs`, `camera.rs` to `src/camera.rs`, `system.rs` to `src/system.rs`, `deck.rs` to `src/deck.rs`.
- `docs/`: the website (GitHub Pages from `main` at `zerolink.yumistack.net`, plain HTML). English is the first language everywhere, others are translations. `index.html` is English with the Thai in `data-th`; run `tools/site-lang.py` after changing it. `README.th.md` is the Thai `README.md`; change both. `docs/pair/` opens the app from a QR code. Its table of what each system can do must stay true. `PRIVACY.md` is the short form of `docs/privacy/`; change both.
- `guide/<language>/*.md`: the guide at `/docs/` of the website. Change it in every language with the feature it tells of, then run `tools/site-docs.py`, which writes `docs/docs/` and `docs/th/docs/`. It takes the names of buttons from the app's texts, so run it after changing those too.
- Video frames never cross the FFI bridge. They go out as GPU texture handles.
- After changing `rust/src/api`, run `flutter_rust_bridge_codegen generate` (2.13.0) in `apps/zero_link` and commit the output.

## Versions

- `X.Y.Z`: X = breaks compatibility or a milestone, Y = new feature, Z = fix or small change. Everything `0.x` is Beta. The first release is `0.0.1`.
- Git tags are the source of truth. Every merge to `main` releases: CI picks the bump from the merged commits (`feat:` = Y, `!` or `BREAKING CHANGE` = X, anything else = Z), builds, tags, and publishes a GitHub Release. Do not edit version numbers by hand.
- While at `0.x`, a breaking change bumps Y. Going to `1.0.0` is a human decision.
- So write commit and PR titles as Conventional Commits.
- Released files are named `ZeroLink-<version>-<System>.<ext>`. The Windows and Android apps update themselves: they look for the ending `-Windows.exe`, `-Android.apk` or `-Android-Control.apk` in the newest release and check the SHA-256 GitHub publishes for it. Don't rename those three.
- The Windows app starts setup with `/UPDATE` and ends itself; up to 0.1.0 it was `/S /UPDATE`. Both must keep working: find the installed folder, end an app that stays open, open the new one.
- The app's name is `Zero Link` wherever a person reads it. Only ids and the repository have a hyphen.
- The Android app's id is `net.yumistack.zerolink`, registered with Google together with the signing key. A phone takes another id or key for another app, so never change either.
- The Linux app has the same id. Up to 0.2 it was `io.github.theexd.zerolink`, whose data folder the app takes over at its start.
- winget and the AUR turn on by themselves once their secrets are set. `packaging/PUBLISHING.md` (Thai) says what the owner does for each place. The Windows files are not signed: SignPath Foundation refused on 25 December 2026, until the project is better known. `packaging/store/` has the texts for the Microsoft Store.

## Rules

- The AppImage brings GStreamer from Ubuntu 24.04. GTK and all that has a driver or a sound server behind it comes from the system. `tools/appimage.sh` lists what may be inside: look at the licence before adding to it.
- Never write or change a Flathub manifest or open its pull request: Flathub forbids AI in both. Its owner does that by hand.
- The licence is MIT. Nothing under the GPL is linked, bundled or needed; x264 is only used where its owner installed it.
- Everything is on GitHub Releases, Android as a sideloaded `.apk` and iOS as an unsigned `.ipa`. Google Play, the Microsoft Store and package managers come beside it, never instead.
- Android has three builds. `-Android.apk`: no accessibility service, no notification listener. `-Android-Control.apk` (`CONTROLLABLE`, `NOTICES`): both, installed with adb. `GooglePlay-ZeroLink-<version>.aab` (`PLAY`, `NOTICES`): no accessibility service, only an artifact of the action that its owner uploads (`packaging/android/play.md`), never in a release.
- The Play build says nothing of accessibility, GitHub, an `.apk`, a driver download or another version of the app, and does not update itself. Put such code behind `hasService` or `hasGitHub` of `lib/android.dart`, or in `android/app/src/control` or `src/updates`. `tools/android-check.sh` proves it in CI.
- Without the accessibility service a phone is controlled through Shizuku (Apache-2.0, its owner installs it). `Shell.kt` is all that runs with the rights of the shell, for this app only: it injects one event while a device controls this one, and tells of copies while a linked device gets them by itself. It ends with the last of the two.
- Before Android's page for accessibility or notification access opens, the app says what it reads and why, and its owner agrees. Google Play demands it.
- Nobody is told how the app is used. The library that reads QR codes would tell Google, so the manifest takes its sender out.
- Google Play Protect stops people from installing an APK with an accessibility service, a notification listener or SMS permissions from a browser or file manager, so `-Android.apk` never has one.
- Everything from the network is untrusted until the peer's certificate fingerprint is pinned.
- Inbound UDP is allowed on Windows by a rule named `Zero Link (<full exe path>)`: this program only, any profile (Windows calls most home networks Public), local subnet only. A second one, `Zero Link outside (<full exe path>)`, lets any address in, and is there only while "Links from outside" is on. Setup keeps it, never makes it.
- Drop video frames before the encoder, never after: later frames reference them.
- On a computer, closing the window hides the app in the tray, so a polite close never ends it. Where there is no tray, closing ends it. Only one copy runs.
- What a feature needs from the system gets an entry in `lib/checks.dart` ("Check this device"). What the owner has to install is a `DeviceCheck.ownerInstalls` and a line in README.
- Enter does the main thing and Esc goes back in every form, dialog and page (`FormKeys` in `widgets.dart`). For a dangerous question Enter is the safe answer.

## Link contract

- mDNS service `_zerolink._udp`, TXT `fp` = lowercase hex SHA-256 of the host certificate, `name` = device name. It is a hint only: `fp` must match a paired peer, and TLS proves it.
- No fixed port. The OS assigns one, free on both IPv4 and IPv6, and the device tries it again next time. QR, mDNS and the address on screen carry it. Never depend on a port being free or ask the user to close another app.
- Pairing URI: `zerolink://pair?h=<ip,ip>&p=<port>&f=<fp>&t=<one-time token>&n=<name>`. The QR code has the same after the `#` of a web page (`docs/pair/`, GitHub Pages) that opens it, so any scanner works. Links from outside the app pair only after the user agrees.
- Six digits (SPAKE2, bound to both certificate fingerprints, both sides confirm) pair devices without a camera. Three wrong tries lock the digits until the user asks for new ones. The QR token is separate.
- A USB cable is a network like any other: tethering of Android, the hotspot of an iPhone. It is told by its driver or name (`lan.rs`) and dialled first. No adb.
- "Links from outside" is on the device to be reached, off until its owner turns it on. It asks the router for a port (UPnP, else NAT-PMP), closes it when turned off and when the app ends, and tells its addresses only to linked devices (`Reach`), which remember them. No server is asked, not even STUN: without a port of the router (CGNAT) only a VPN helps, and the app says so.
- A caller from outside gets nothing at all while that is off, and otherwise a Retry, a handshake, and an answer only with the certificate of a paired device: never a pairing, by code or digits. Callers are limited in number and rate apart from local ones, which they must not crowd out. What counts as local is `lan::is_local`; `tools/outside-check.sh` tries it all through a real router.
- Every device is equal: each one hosts, dials, advertises and browses, so any pair links (PC, phone, tablet, any OS). Desktop does mDNS with `mdns-sd` in Rust. Mobile does it with the OS service (`bonsoir` in Dart), because raw multicast on iOS needs an Apple entitlement and on Android a multicast lock.

## Media and input contract

- H.264 everywhere, through the OS encoder and decoder (Media Foundation, GStreamer, MediaCodec, VideoToolbox), so one path covers every GPU vendor. HEVC only where the hardware of both sides has it; anything that fails goes on in H.264 by itself. HEVC on Windows needs an extension from its store, which the owner installs.
- Pictures reach the viewer in SDR: Flutter's textures show no HDR. An HDR desktop on Windows is captured as FP16 and tone-mapped on the GPU.
- Each frame is one QUIC unidirectional stream. The sender skips frames before encoding while earlier ones are still in flight; a lost reference asks for a keyframe.
- Input goes on its own reliable stream with a higher priority than video. Anything held is released when the link ends.
- Sound is part of viewing: Opus in QUIC datagrams, 10 ms each, never sent again. It flows only while the viewer keeps a stream open that asks for it, so older versions still work. Never wait for it, and never let it wait in a queue.
- The viewer chooses size, rate and quality of what it receives. With control it also changes the shared display until the view ends: then everything there is as before. An extra one keeps what it was given, and on Linux only those change.
- iOS shares its screen through the extension `Broadcast` (50 MB), which encodes and hands the stream to the app through their app group. Tools that sideload rename that group, so ask for its name, never write it out.
- No app can control iOS. The viewing device is a Bluetooth HID device instead (`rust/src/hid.rs`): Windows, Linux and Android. After changing the report map, every iPhone has to pair again.
- One button on phones and tablets says what fingers do on the picture: `Mouse` moves the pointer, `Touch` sends every finger as it is, `Controller` has only its own buttons, `View only` zooms and sends nothing. Keyboards and real controllers work in all of them.
- Pens, fingers as they are, and controllers came with minor 3; `Input::minor` says so, and an older peer never gets them. Controllers are uinput on Linux and ViGEmBus on Windows, which its owner installs: it is unmaintained, so never bundle or fetch it, and say what is missing. Rumble and that a controller is not possible come back on the one-way stream 11.
- The controller on the screen (`pad_layout.dart`) is arranged by its owner, sideways and upright apart, at places that are parts of the free room, so that nothing leaves a screen. Its styles change signs and places only: over there it is always one of an Xbox, by the place of each button.
- The speed and acceleration of the pointer are computed where the hand is, and only for steps: a touchpad and a captured mouse.
- A phone as camera and microphone is a second `Screen` with the permission `camera`: one-way streams 14 to 18 and datagrams of kind 2 do what 1 to 4, 10 and kind 1 do for a screen. A phone offers itself on the two-way stream 9. One computer at a time has it, whichever lens.
- The camera runs only while the phone says so, with one tap to stop it: Android in a foreground service that Android lets start only in front, iOS only while the app is in front, on an iPad in full screen. A camera that gives no picture ends with a sentence that `camera_page.dart` knows, never in silence.
- Programs get the camera from PipeWire, from v4l2loopback (GPL, its owner installs it, only `ioctl` and `write` are used) or from `zero_link_camera.dll`. A service of Windows loads that one, so setup puts it in `Common Files`, never in a folder that anybody may write to, and the class id stays. The microphone on Windows is VB-CABLE, which its owner installs: link only.
- Input stays on the display that is viewed, wherever the pointer was before.
- One device at a time views a display. On Windows and Linux several devices view different displays at once; on a phone one device views at a time.
- The extra displays on Windows, as many as wanted, are made by the signed Virtual Display Driver (MIT), fetched at build time by `tools/extra-display.sh`. It turns on all that its settings count each time that it starts, so `driver.rs` keeps that count at those in use; its owner agrees to each change. The service `ZeroLinkDisplays` (`core-guard`, only in Program Files, there with the first display) has it run only while the app holds a pipe open, and off at every start of Windows. Never have it do more for the app than that. The uninstaller removes both, the driver only when this app installed it.
- On Linux the desktop makes them (`core-media/src/linux/extra.rs`: KDE, GNOME, sway, Hyprland), and they go when this app ends, also after a crash. KDE up to Plasma 6.7 allows it only to an app whose desktop file asks for it with its full path.
- A device always says who sees or controls it, every viewer by name, with a way to end it at once: a computer in the app and its tray, Android in a notification.
- UAC questions, elevated windows and the lock screen of Windows go through the service `ZeroLinkGuard` (`crates/core-guard`, off until its owner turns it on, only in Program Files). It does not trust the app: input counts only when a device on its own list sealed it, and on a protected screen only after the person at that device agreed to this very one (one-way streams 12 and 13). Never give the service a network, a path, a command or an unsealed input.
- Extra displays are like monitors that stay plugged in: only the owner adds and removes them, on the computer itself. `extra-displays.json` in the data folder keeps their size and place, which no lost link, other viewer or start of the app changes. While the app is closed they are off.
- Being paired is not permission. Viewing this screen and controlling this device are allowed per paired device, off until its owner turns them on.

## Files and clipboard contract

- Two-way stream kinds: 1 and 2 are SSH, 3 sends files, 4 a clipboard text, 5 asks to change a display, 6 is media, 7 the system, 8 notifications, 9 the camera, 10 the deck, 11 a clipboard picture. A new kind raises `PROTOCOL_MINOR`, not the version, so older peers still link.
- The owner accepts every file offer on the receiving device. A lost link goes on where it stopped, and nothing there is ever replaced.
- What an iPhone or iPad shows of its own files is the app's `Documents`, called Zero Link as in the Files app, and folders that its owner opened with the picker (`Folders.swift` keeps their bookmarks). Never show what is above them.
- What is copied, text or else a picture (PNG, up to 32 MB and 40 megapixels, checked before it is unpacked), goes by itself only while both devices allow it, and by hand (the button, always there) to one that allows it. Never what a password manager marks as secret.
- Android from 10 on lets only the app in front read the clipboard, so a copy goes at once through Shizuku, else when Zero Link gets the focus. iOS asks at every read, so it sends only when tapped. What came from another device never goes on: Android marks it with a label of its own, elsewhere `taken` in `share.rs` knows it.
- Notifications of an Android phone go to devices with `notices`, only while one is linked and reads them, and are never stored. Secret, ongoing and media ones, those of parts of the system and of apps its owner left out stay there. Before Android 15 nothing marks one-time codes, so the SMS app is left out until its owner lets it in.

## Computer contract

- Any device can look after a computer, never a phone. Media (`media`) and load and power (`system`) are separate permissions, checked on every stream and watched while it is open. Nothing is read while no page is open there.
- What a system does not tell is absent, never 0. Only the power actions that work now without a password are offered. Restart and shut down ask on the asking device first.
- A computer tells its network cards only with `system`, and the other device forgets them once that is taken back. The magic packet is a broadcast, which iOS forbids without an entitlement, so waking is not there.

## Deck contract

- A deck is kept on the device that shows it, one for all computers (`lib/deck/`). Its file is untrusted: `MacroDeck.read` refuses it whole, and an import shows what every button does before it is kept.
- Every act is its own request with its own permission, checked on the computer each time: keys and text `control`, players and volumes `media`, power and the program in front `system`, opening anything `terminal`. Nothing is opened through a shell.
- Scripts (rhai) run on the device with the deck, in `src/deck/script.rs`, which has their limits. They hand the same acts to the same code as buttons, so a new act is for both.
- The program in front is told as its name only, never the title of a window, and not at all where the desktop does not tell (GNOME on Wayland).

## SSH contract

- Hosts are saved, with several addresses tried in turn. A session reconnects by itself and says truthfully whether what was running survived.
- To a linked device, SSH runs inside the link: no extra port, no password, and only with that device's terminal, files or forward permission.
- On phones and tablets the terminal keeps its size while keyboard and key panel take turns: a new size makes the shell draw again. What is typed goes out letter by letter, always before its Enter.
- A changed host key is never accepted by itself. Nothing is ever installed on a server.
- Secrets live in one encrypted file whose key is in the OS keystore. The UI can set them, not read them back.
