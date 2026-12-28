<div align="center">

<img src="docs/img/icon-180.png" width="88" alt="">

# Zero Link

See, control and send files between any two of your devices<br>
Windows, Linux, Android, iPhone and iPad

[![Newest version](https://img.shields.io/github/v/release/9TheeXD/Zero-Link?include_prereleases&label=beta&color=00674f)](https://github.com/9TheeXD/Zero-Link/releases)
[![MIT](https://img.shields.io/badge/license-MIT-00674f)](LICENSE)

[Website](https://zerolink.yumistack.net/) &nbsp;|&nbsp; [Docs](https://zerolink.yumistack.net/docs/) &nbsp;|&nbsp; [Install](#install) &nbsp;|&nbsp; [Get started](#get-started) &nbsp;|&nbsp; [How to](#how-to) &nbsp;|&nbsp; [ภาษาไทย](README.th.md)

<img src="docs/img/screen.webp" width="820" alt="Seeing and controlling a PC from a tablet, with a row of keyboard keys below">

</div>

Devices link directly, over your own network or a USB cable, and over the internet if you turn that on. Everything is encrypted all the way, with no account and no server in between. It is still in beta.

| | |
|---|---|
| **Screens** | See and control the screen of another device, or use tablets as extra displays of a PC, several at once |
| **Terminal and files** | SSH and SFTP to a paired device or any server, and drag files from one to the other |
| **A phone that helps the PC** | As its camera and microphone, a game controller, or a Macro Deck with your own buttons |
| **One device to the next** | Clipboard, notifications, music and volume, and waking, locking or shutting down a PC |

Other devices can see the screen of an iPhone or iPad, and control it over Bluetooth. Linux shares its screen on Wayland only.

## Install

On Windows, one command is enough:

```powershell
winget install zerolink
```

For the other systems, choose a name to see the steps. All files are in [Releases](https://github.com/9TheeXD/Zero-Link/releases).

<details>
<summary><b>Windows 10 and 11</b></summary>

If the command above finds nothing, use the full name:

```powershell
winget install --id 9TheeXD.ZeroLink -e
```

Or download a file from [Releases](https://github.com/9TheeXD/Zero-Link/releases):

- `ZeroLink-…-Windows.exe` is the installer. It opens the firewall for this app only, and only for devices in the same network until you turn on "Links from outside".
- `ZeroLink-…-Windows-Portable.zip` needs no setup. Unpack it, open `zero_link.exe` and allow the firewall in the app.

The Windows files are not signed yet, so SmartScreen warns when you open them. Choose "More info", then "Run anyway". You can check a file against `SHA256SUMS.txt`.

</details>

<details>
<summary><b>Android 7 or newer</b></summary>

1. Download `ZeroLink-…-Android.apk` from [Releases](https://github.com/9TheeXD/Zero-Link/releases) (for arm64 devices).
2. Tap the file, allow installing apps from outside the Store, and install it.
3. To let other devices control this one, the app takes you through the free app [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) step by step.

<details>
<summary>The full version, <code>Android-Control</code>: control without Shizuku, and notifications on the PC</summary>

The full version uses Android's accessibility service. Google blocks such a file when it is opened on the phone, so install it from a computer. Most people do not need it: the usual app is controlled through Shizuku.

1. On the phone, open Settings > About phone and tap "Build number" 7 times. Then turn on "USB debugging" in Developer options.
2. On the computer, install adb and open a new terminal: Windows `winget install Google.PlatformTools`, Arch `sudo pacman -S android-tools`, Ubuntu or Debian `sudo apt install adb`
3. Connect the phone by USB, type `adb devices`, and tap "Allow" on the phone.
4. Download the file from [Releases](https://github.com/9TheeXD/Zero-Link/releases) and type in its folder `adb install -r ZeroLink-X.Y.Z-Android-Control.apk` (with the real version).
5. Open the app and follow what it says to turn on the accessibility service. Android 13 or newer may want "Allow restricted settings" in App info first.

It replaces the usual app and keeps its devices. If adb says `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, remove the app first.

</details>

</details>

<details>
<summary><b>iPhone and iPad</b></summary>

1. Set up [SideStore](https://sidestore.io), [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io).
2. Download `ZeroLink-…-iOS.ipa` from [Releases](https://github.com/9TheeXD/Zero-Link/releases) and open it with that program.
3. If it asks about App Extensions, choose **Keep App Extensions**. Without them the screen cannot be shared.

A free Apple ID holds only 3 such apps at a time, SideStore or AltStore included, and they have to be renewed every 7 days.

</details>

<details>
<summary><b>Linux</b></summary>

<details>
<summary>Arch and others with pacman</summary>

Download `ZeroLink-…-Arch.pkg.tar.zst` from [Releases](https://github.com/9TheeXD/Zero-Link/releases), then type in that folder:

```bash
sudo pacman -U ZeroLink-*-Arch.pkg.tar.zst
```

</details>

<details>
<summary>Others: Ubuntu, Debian, Fedora</summary>

The AppImage runs on Ubuntu 24.04, Debian 13, Fedora 40 or newer (it needs GTK 3 and glibc 2.39). Download `ZeroLink-…-Linux-x86_64.AppImage` from [Releases](https://github.com/9TheeXD/Zero-Link/releases), then type in that folder:

```bash
chmod +x ZeroLink-*.AppImage
```

```bash
./ZeroLink-*.AppImage
```

Or use `ZeroLink-…-Linux.tar.gz`, which needs GTK 3 and GStreamer 1.22 or newer (base, bad, and the plugins for PipeWire and PulseAudio).

To let other devices control this PC, give the app the right to do so once: see "Let other devices control Linux" below.

</details>

</details>

The Windows and Android apps update themselves. On other systems the app takes you to the download.

## Get started

1. Open the app on both devices, in the same network.
2. On one of them, choose the other from the list of devices nearby and type the 6 digits it shows, or scan its QR code.
3. On the device that is to be seen or controlled, turn on what the other one may do. Everything is off at first.

From then on they link by themselves when you open the app. If they do not see each other in the list, type the `IP:port` shown on the other device. The port changes by itself when another program uses it.

While another device sees or controls this one, the app names each of them and has a button to stop at once. On a computer the tray icon shows it too.

If something does not work, open **Settings > Check this device**. The app says what the system still lacks, with a button that fixes it or opens the right page.

<p align="center">
<img src="docs/img/files.webp" width="410" alt="The files page, with this device and a server side by side">
<img src="docs/img/term-zero-link.webp" width="410" alt="A terminal connected to a server">
</p>

## How to

### Connect

<details>
<summary><b>Use a USB cable</b></summary>

Faster and steadier than Wi-Fi, between a computer and a phone or tablet. The two find each other as if they were in the same network.

- Android: plug in the cable, then turn on "USB tethering" in the settings of the phone.
- iPhone, iPad: turn on Personal Hotspot, plug in the cable and tap "Trust".

With both a cable and Wi-Fi, the app takes the cable. If it is already connected over Wi-Fi, disconnect and connect again. The computer may use the internet of the phone meanwhile.

</details>

<details>
<summary><b>Links from outside</b></summary>

Off at first. Turn it on under **Settings > Links from outside** on the device you want to reach, then link the two at home once.

- It works only between devices that are already paired, and pairing works only in the same network. Any other device that calls gets no answer.
- The app asks your router to open a port (UPnP or NAT-PMP), and closes it when you turn this off or quit. There is no server in between and no account.
- If the address of your home connection changes, link at home once more.
- If your provider gives your home no address of its own (CGNAT), this cannot work, and the app says so. Install a VPN such as Tailscale or WireGuard on both devices and link at home once. After that it works as if they were in the same network.

</details>

<details>
<summary><b>Leave the app or turn the screen off</b></summary>

Linked phones and tablets stay linked, with a silent notification that names the other device. You can turn that off in the settings to save battery. Swiping the app away ends the link.

If Android ends the link after a while in the background, open Settings > Check this device > "Keep running in the background" and set the battery use of the app to "Unrestricted".

On Windows and Linux, closing the window leaves the app in the tray, next to the clock. To end it, choose "Quit" from the menu of the icon. On a Linux desktop without a tray (such as GNOME without the extension), closing the window ends the app.

</details>

### Screens and control

<details>
<summary><b>Extra displays</b></summary>

On Windows they use the [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver) (MIT). Linux needs no driver, on KDE Plasma 6, GNOME, Sway and Hyprland.

Add and remove them in the settings of the app on the PC, up to 16 on Windows and 8 on Linux. They are like monitors that stay plugged in: size and place stay when the link is lost, another device views them, or the app starts again. While the app is closed they are off. One device at a time can view each of them. The device that views may choose the size, also 4:3 and 3:2 for tablets.

On Sway and Hyprland the owner of the PC has to agree to share it first. KDE before Plasma 6.8 allows it only to the Arch package.

</details>

<details>
<summary><b>Zoom into the screen you see</b></summary>

Spread or pinch two fingers on the screen or touchpad, except in "Touch" mode, which has buttons for it under "More". The real screen over there does not change. With a mouse, zoom from the "More" button, or hold Ctrl+Alt+Shift and turn the wheel. Under "Pointer, zoom and controller" you choose whether the picture moves when the pointer reaches the edge, keeps the pointer in the middle, or stays where it is.

</details>

<details>
<summary><b>Pens, several fingers and game controllers</b></summary>

On a Windows or Linux screen that you may control, a pen sends its pressure, its tilt and its eraser. One button chooses what fingers do. "Touch" sends every finger as it is (to Android too), "Mouse" moves the pointer, "Controller" opens one on the screen, and "View only" sends no touch at all. Typing works in all of them. Under "More" you set the speed of the pointer and turn the device in place of a stick.

The controller on the screen comes in the styles of Xbox, PlayStation, Nintendo and older consoles. Tap "Arrange the controller" to move, resize, hide or add buttons. Games always see an Xbox controller, so the places of the buttons match while the signs in a game are those of Xbox.

A real controller connected to the device you view with works right away, and rumbles with the game. On a computer you can capture the mouse to play. Linux has to run Wayland for this.

</details>

<details>
<summary><b>See and control Android</b></summary>

- See the screen: allow the other device in the app first. When it asks to see, Android asks once more, and Zero Link has to be open on the screen then.
- Control it: install the free app [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) and start it with "Start via Wireless debugging". It needs no root, and no computer from Android 11 on. The app takes you through it. Shizuku has to be started again after each restart of the phone. Thai is typed through the clipboard of the phone, so what was copied there is lost. Some makers, such as Xiaomi, also need "USB debugging (Security settings)".
- Send the clipboard automatically: from Android 10 on, it is sent when you open Zero Link, and with Shizuku at once from any app. The **Send clipboard** button always works.
- Without Shizuku, or to see notifications on the PC: use the file `Android-Control`, described under Android above. Most people do not need it.

</details>

<details>
<summary><b>See and control an iPhone or iPad</b></summary>

- See the screen: allow the other device in the app first. When it asks to see, iOS asks once more, and Zero Link has to be open then.
- Control it: iOS lets no app tap or type, so the device that views acts as a Bluetooth device. That works from Windows, Linux and Android with Bluetooth, close by. Pair it in the Bluetooth settings of the iPhone, then turn on Accessibility > Zoom or AssistiveTouch. The app takes you through it, and says so if a device cannot do this.

</details>

<details>
<summary><b>Let other devices control Linux</b></summary>

The Arch package sets this up. With the AppImage or the `.tar.gz`, run this once and sign in again:

```bash
echo 'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"' | sudo tee /etc/udev/rules.d/70-zero-link-uinput.rules
echo uinput | sudo tee /etc/modules-load.d/zero-link.conf
```

</details>

<details>
<summary><b>Administrator questions and the lock screen of Windows</b></summary>

Windows normally lets no app answer its administrator questions or use the lock screen. To do that from another device, turn on "Administrator questions and sign-in screen" in the settings of the app on that PC. It is off at first, and the app has to be installed in Program Files. After a restart, sign in at the PC once, because the app starts after that.

</details>

### A phone with a PC

<details>
<summary><b>Use a phone as camera and microphone</b></summary>

Start it from either side. On the phone, choose the computer and tap "Be the camera of …". Or first allow "Camera and microphone" for that computer, then start it there. After that, choose the camera and microphone named `Zero Link` in the program you use. The phone always says who uses it and stops with one tap. One computer at a time can have it.

- Windows: the camera needs Windows 11 and the app installed by its setup. The microphone needs VB-CABLE; then choose the microphone named `CABLE Output`.
- Linux: OBS works right away. Firefox on some distributions needs `media.webrtc.camera.allow-pipewire` turned on in `about:config`. For Chrome, turn on `chrome://flags/#enable-webrtc-pipewire-camera`, or install v4l2loopback, which works with every program.
- iOS: Zero Link has to stay open on the screen, and in full screen on an iPad. Android may leave the app.

</details>

<details>
<summary><b>Macro Deck (shortcut buttons)</b></summary>

Tap "Macro Deck (shortcut buttons)" on the page of a connected computer, then the pencil to arrange your own buttons. A button can press keys, type text, control music and volume, lock or shut down the PC, open a program, file or website, or do several of these in a row. Each uses the permission you turned on at that computer. Opening programs needs "Open a terminal".

The deck can change its page with the program in front, once "System" is allowed. That works on Windows, KDE Plasma, Hyprland, Sway and X11. GNOME on Wayland does not tell other apps which program is in front.

For buttons with conditions or repeats, write a script in [Rhai](https://rhai.rs/book/). The editor lists all commands. A script can do what buttons can, and cannot open files or use the network.

</details>

<details>
<summary><b>Control a PC without opening its screen</b></summary>

Allow "Music and volume" or "System" on the PC first (Windows and Linux). Other devices can then control music, set the volume of each program, see the load, and lock, suspend, restart or shut down the PC.

Windows, Linux and Android can wake a PC that is off. Turn on Wake-on-LAN in its BIOS and network card first, and link the two once after allowing "System". iOS cannot, since Apple does not let ordinary apps send to the whole network.

Locking on Linux uses a screen locker that listens to logind, such as those of KDE and GNOME, or hypridle.

</details>

<details>
<summary><b>Notifications of a phone on the PC</b></summary>

Use the file `Android-Control`, allow "Notifications" for the device you want, and follow the app. Notifications then appear on the PC, where you can dismiss them and answer messages. You choose which apps are left out. On Android 14 or older the SMS app starts left out, because the system does not hide one-time codes. An iPhone cannot send its notifications yet.

</details>

## What you install yourself

Some features use parts that do not come with the app. Install only what you need.

<details>
<summary><b>See the whole list</b></summary>

| System | What for | Install |
|---|---|---|
| Windows | Viewing in HEVC (without it the app uses H.264) | [HEVC Video Extensions](https://apps.microsoft.com/detail/9NMZLZ57R3T7) from the Microsoft Store, and a graphics card that can do it |
| Windows | Controllers of other devices in games on this PC | [ViGEmBus](https://github.com/nefarius/ViGEmBus/releases/latest) (BSD-3-Clause). Its developer no longer maintains it, but it still works |
| Windows | A phone as microphone | [VB-CABLE](https://vb-audio.com/Cable/), a driver by VB-Audio. Free for personal use; for work see the [terms](https://vb-audio.com/Services/licensing.htm) |
| Windows | An iPhone or iPad on a cable | [Apple Devices](https://apps.microsoft.com/detail/9np83lwlpz9k) or iTunes (by Apple) |
| Linux | Sharing the screen | `xdg-desktop-portal` with the one for your desktop (`-kde`, `-gnome`, `-hyprland`, `-wlr`), and `gst-plugin-pipewire` |
| Linux | Seeing and sharing video (in the AppImage already) | H.264 plugins of GStreamer, such as `gst-plugins-bad`, `gst-plugin-va`, `gst-libav` |
| Linux | Keeping SSH passwords | `gnome-keyring` or `kwallet` |
| Linux | A phone as camera in programs that do not know PipeWire cameras, such as Zoom, Discord, Chrome | [v4l2loopback](https://github.com/v4l2loopback/v4l2loopback) (GPL-2.0), a kernel module. On Arch: `v4l2loopback-dkms` |
| Linux | A phone as camera in OBS, Firefox | `gst-plugin-pipewire` and `wireplumber` (the first is in the AppImage) |
| Linux | Staying in the tray when the window closes | `libayatana-appindicator` |
| Linux | Other devices set the volume | `pactl` (package `libpulse` on Arch) |
| Linux | Controlling an iPhone or iPad | [BlueZ](https://www.bluez.org/) (package `bluez`), then `sudo systemctl enable --now bluetooth` |
| Linux | Other devices open files and websites | `xdg-utils` (MIT) |
| Android | Being controlled (not needed with `Android-Control`), and sending the clipboard at once from any app | [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) (Apache-2.0) |
| All | Links from outside when the router cannot open a port | A VPN such as [Tailscale](https://tailscale.com/download) (BSD-3-Clause) or [WireGuard](https://www.wireguard.com/install/) (GPL-2.0 and MIT) |

</details>

## Privacy

No account, no tracking and no server of ours. Read the [privacy policy](PRIVACY.md).

## Licence

[MIT](LICENSE)
