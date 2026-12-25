# What you install yourself

Some features need a driver or a program that Zero Link does not bring, because of its licence or because it has to fit your system. Install only what you need.

**Settings** > [[checkNow]] shows what is missing on this device and opens the right page.

## Windows

| For | Install |
|---|---|
| Viewing in HEVC. Without it the app uses H.264. | [HEVC Video Extensions](https://apps.microsoft.com/detail/9NMZLZ57R3T7) from the Microsoft Store, and a graphics card that can do it |
| Game controllers of other devices | [ViGEmBus](https://github.com/nefarius/ViGEmBus/releases/latest). Its developer no longer maintains it, but it still works. |
| A phone as microphone | [VB-CABLE](https://vb-audio.com/Cable/) by VB-Audio. Free for personal use; for work see its [terms](https://vb-audio.com/Services/licensing.htm). |
| An iPhone or iPad on a cable | [Apple Devices](https://apps.microsoft.com/detail/9np83lwlpz9k) or iTunes, by Apple |

## Linux

| For | Install |
|---|---|
| Sharing the screen | `xdg-desktop-portal` with the one for your desktop (`-kde`, `-gnome`, `-hyprland`, `-wlr`), and `gst-plugin-pipewire` |
| Seeing and sharing video | H.264 plugins of GStreamer, such as `gst-plugins-bad`, `gst-plugin-va`, `gst-libav`. They are in the AppImage already. |
| Saving SSH passwords and keys | `gnome-keyring` or `kwallet` |
| A phone as camera in OBS or Firefox | `gst-plugin-pipewire` and `wireplumber` |
| A phone as camera in Zoom, Discord, Chrome | [v4l2loopback](https://github.com/v4l2loopback/v4l2loopback). On Arch: `v4l2loopback-dkms` |
| Staying in the tray | `libayatana-appindicator` |
| Volume from other devices | `pactl`, in the package `libpulse` on Arch |
| Controlling an iPhone or iPad | [BlueZ](https://www.bluez.org/), then `sudo systemctl enable --now bluetooth` |
| Opening files and websites from a Macro Deck | `xdg-utils` |

## Android

| For | Install |
|---|---|
| Being controlled, and sending the clipboard at once from every app | [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api). Not needed with [Android-Control](install#the-full-version-android-control) for being controlled. |

## Every system

| For | Install |
|---|---|
| Links from outside when the router cannot open a port | A VPN such as [Tailscale](https://tailscale.com/download) or [WireGuard](https://www.wireguard.com/install/) |
