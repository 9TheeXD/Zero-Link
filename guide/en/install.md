# Install Zero Link

Choose your system. All files are free and on GitHub Releases.

## Windows

Windows 10 or 11. Open a terminal and type:

```
winget install zerolink
```

If that finds nothing, use the full name:

```
winget install --id 9TheeXD.ZeroLink -e
```

You can also download a file from [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases):

- `ZeroLink-…-Windows.exe` is the installer. It opens the firewall for this app only, and only for your local network.
- `ZeroLink-…-Windows-Portable.zip` needs no setup. Unpack it, open `zero_link.exe` and choose [[firewallAllow]] when the app asks about the firewall.

!!! note
    The files are not signed yet, so Windows SmartScreen warns when you open them. Choose "More info", then "Run anyway". `SHA256SUMS.txt` beside the files lets you check that yours is the right one.

Use the installer rather than the zip if you want a phone as [the camera of this PC](camera) or need the [administrator questions](windows-admin) of Windows.

## Android

Android 7 or newer, on an arm64 device.

1. Download `ZeroLink-…-Android.apk` from [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases).
2. Tap the file, allow installing apps from this source, and install it.

This is the right file for most people. Other devices can control the phone through the free app [Shizuku](android#control-it-with-shizuku).

### The full version, Android-Control

It can be controlled without Shizuku, through Android's accessibility service, and it can [show its notifications on a PC](notifications). Google blocks such a file when it is opened on the phone, so it is installed from a computer.

1. On the phone, open Settings > About phone and tap "Build number" 7 times. Then turn on "USB debugging" in Developer options.
2. On the computer, install adb and open a new terminal. Windows: `winget install Google.PlatformTools`. Arch: `sudo pacman -S android-tools`. Ubuntu or Debian: `sudo apt install adb`.
3. Connect the phone by USB, type `adb devices`, and tap "Allow" on the phone.
4. Download `ZeroLink-…-Android-Control.apk`, and in its folder type the line below with the real version.
5. Open the app and follow what it says to turn on the accessibility service.

```
adb install -r ZeroLink-X.Y.Z-Android-Control.apk
```

It replaces the usual app and keeps its devices. If adb says `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, remove the app first.

## iPhone and iPad

The app is not in the App Store. A tool that installs apps from a file is needed.

1. Set up [SideStore](https://sidestore.io), [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io).
2. Download `ZeroLink-…-iOS.ipa` from [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases) and open it with that tool.
3. If it asks about App Extensions, choose "Keep App Extensions". Without them the device cannot share its screen.

A free Apple ID holds 3 such apps at a time, the tool included, and they have to be renewed every 7 days.

## Linux

### Arch and others with pacman

Download `ZeroLink-…-Arch.pkg.tar.zst` from [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases), then type in that folder:

```
sudo pacman -U ZeroLink-*-Arch.pkg.tar.zst
```

### Ubuntu, Debian, Fedora

The AppImage runs on Ubuntu 24.04, Debian 13 and Fedora 40, or newer. Download `ZeroLink-…-Linux-x86_64.AppImage`, then type in that folder:

```
chmod +x ZeroLink-*.AppImage
./ZeroLink-*.AppImage
```

`ZeroLink-…-Linux.tar.gz` works too. It needs GTK 3 and GStreamer 1.22 or newer.

### Let other devices control this PC

The Arch package sets this up. With the AppImage or the `.tar.gz`, run this once and sign in again:

```
echo 'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"' | sudo tee /etc/udev/rules.d/70-zero-link-uinput.rules
echo uinput | sudo tee /etc/modules-load.d/zero-link.conf
```

## After installing

Open **Settings** and choose [[checkNow]] under [[checkDevice]]. The app looks at everything its features need from your system. What is missing gets a button that fixes it or opens the right page.

![The page Check this device on Windows](checks)

[What you install yourself](extras) lists the drivers and programs that some features need.

## Updates

The app looks for a new version at most once a day. On Windows and Android, choose [[updateNow]] and it downloads, checks and installs the update. On the other systems it takes you to the download.

## Remove it

- Windows: Settings > Apps > Zero Link > Uninstall. The driver for extra displays goes too, if the app installed it.
- Android, iPhone and iPad: remove it like any other app.
- Arch: `sudo pacman -R zero-link-bin`. AppImage: delete the file.
