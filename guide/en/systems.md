# What each system can do

Any two devices link. What they can do together depends on what their systems allow.

## Be seen and controlled

| | Windows | Linux | Android | iPhone, iPad |
|---|---|---|---|---|
| Show its screen | Yes | Wayland only | Yes, asks each time | Yes, asks each time |
| Its sound | Yes | Yes | Android 10 or newer | Yes |
| Be controlled | Yes | Yes | With [Shizuku](android#control-it-with-shizuku) | [Over Bluetooth](iphone#control-it-over-bluetooth) |
| Extra displays | Up to 16 | KDE, GNOME, Sway, Hyprland | No | No |
| Give its terminal and files | Yes | Yes | No | No |
| Music, load and power | Yes | Yes | No | No |

## Use other devices

| | Windows | Linux | Android | iPhone, iPad |
|---|---|---|---|---|
| See and control Windows, Linux, Android | Yes | Yes | Yes | Yes |
| Control an iPhone or iPad | Bluetooth | Bluetooth | Bluetooth | No |
| Servers, terminal, files | Yes | Yes | Yes | Yes |
| Macro Deck | Yes | Yes | Yes | Yes |
| Wake a PC | Yes | Yes | Yes | No |

## Between a phone and a PC

| | Android | iPhone, iPad |
|---|---|---|
| Camera and microphone of a PC | Yes, also in the background | While the app is on the screen |
| Send the clipboard automatically | At once with Shizuku, else when you open the app | No, by hand |
| Receive the clipboard automatically | Yes | While the app is open |
| Notifications on other devices | With [Android-Control](install#the-full-version-android-control) | No |

## Versions

- Windows 10 or 11. A phone as camera needs Windows 11.
- Android 7 or newer, arm64.
- iOS or iPadOS 15 or newer.
- Linux with GTK 3 and glibc 2.39, 64-bit x86.
