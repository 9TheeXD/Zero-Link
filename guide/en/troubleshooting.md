# When something does not work

Begin with **Settings** > [[checkNow]] on both devices. It finds most causes and has a button for each.

## The devices do not find each other

- Is Zero Link open on both? On a phone it has to be on the screen for pairing.
- Are both in the same network? A guest Wi-Fi often keeps its devices apart.
- Windows: does the app show [[firewallAllow]] for the firewall?
- iPhone, iPad: is Zero Link turned on under Settings > Privacy & Security > Local Network?
- Is a VPN on? Turn it off on both and try again.
- Still nothing? [Type the address](pair#if-the-device-is-not-in-the-list).

## The digits do not work

They are good for 5 minutes. After three wrong tries they are locked, and [[newCode]] on the device that shows them makes new ones.

## The screen stays black or green, or stutters

1. Choose H.264 under [[videoFormat]] in [[viewOptions]].
2. Choose a smaller [[pictureSize]] and a lower [[pictureQuality]].
3. Use a cable, or Wi-Fi with 5 GHz.
4. Update the driver of the graphics card.

[[showSpeed]] tells whether the network or the decoding is slow.

## I see the screen but cannot control it

The toolbar says [[viewOnly]] if [[controlTitle]] is off on the other device. If it is on, see [taps and keys do nothing](control#if-taps-and-keys-do-nothing).

## The link ends when the phone is in my pocket

See [if Android ends the link after a while](background#if-android-ends-the-link-after-a-while).

## Extra displays slow the PC down or do not go away

Up to 0.3.2, Windows turned on every extra display as soon as it started, also removed ones. After the update to 0.3.3 or newer, do this once on the PC:

1. Open **Settings** in Zero Link and find [[extraDisplay]].
2. Press [[extraRemoveSpare]]. If the button is not there, add or remove one display.

This also brings the newer driver, which costs the PC less. If the PC is still slow, see [extra displays on Windows](extra-displays#on-windows).

## Linux does not share its screen

It works on Wayland only and needs `xdg-desktop-portal` with the part for your desktop. See [what you install yourself](extras#linux).

## Linux cannot save servers

It needs a keyring. Start GNOME Keyring or KWallet, then open Zero Link again.

## The update does not install

Download the new version from [GitHub Releases](https://github.com/9TheeXD/Zero-Link/releases) and install it over the old one. Devices and settings stay.

## Report a problem

Open an [issue on GitHub](https://github.com/9TheeXD/Zero-Link/issues) with the version of the app (at the end of **Settings**), both systems, and what you did. Leave out addresses, passwords and codes.
