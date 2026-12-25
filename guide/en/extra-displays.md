# Extra displays

Use a tablet, a phone or another PC as one more monitor, with a display of its own that the PC does not need to have plugged in.

## On Windows

1. On the PC, open **Settings** in Zero Link and find [[extraDisplay]].
2. Press **+**. The first time, Windows asks for permission and whether to trust the driver.
3. On the other device, open the screen of the PC and pick the new display under [[chooseDisplay]].

There can be up to 16, and each can be seen by another device. **−** removes the last one. Move them to their place in the display settings of Windows.

The driver is the [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver), which is open source. It comes with the app and is removed with it.

## On Linux

Nothing has to be installed. The device that views adds the display.

1. Open the screen of the PC.
2. Under [[chooseDisplay]], choose [[addExtraDisplay]].

This works on KDE Plasma 6, GNOME, Sway and Hyprland. On Sway and Hyprland, the owner of the PC has to agree to share it first. KDE before Plasma 6.8 allows it only to the Arch package of Zero Link.

The display goes away when you stop viewing.

## From the device that views

[[addExtraDisplay]] works for Windows too, once the PC has been set up. The display then gets the size of this device, and goes when you stop viewing.

!!! tip
    Over a [USB cable](cable), an extra display feels closest to a real one.
