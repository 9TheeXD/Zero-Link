# Extra displays

Use a tablet, a phone or another PC as one more monitor, with a display of its own that the PC does not need to have plugged in.

## On Windows

1. On the PC, open **Settings** in Zero Link and find [[extraDisplay]].
2. Press [[addOneDisplay]]. Windows asks for permission, and the first time also whether to trust the driver.
3. On the other device, open the screen of the PC and pick the new display under [[chooseDisplay]].

There can be up to 16, and each can be seen by another device. Move them to their place in the display settings of Windows. While one is added or removed, all extra displays go dark for a few seconds.

The app and other devices call them Zero Link 1, 2 and so on. The numbers in the display settings of Windows are its own and can differ. Its button **Identify** shows which is which.

Every display that is there costs the PC some work, also when nobody looks at it. If the PC gets slow, remove those that you do not use, or choose a smaller size. If the page says that there are displays that are not used, press [[extraRemoveSpare]].

The driver is the [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver), which is open source. It comes with the app and is removed with it.

## On Linux

Nothing has to be installed. On the PC, open **Settings** in Zero Link, find [[extraDisplay]] and press [[addOneDisplay]]. Then pick it on the other device under [[chooseDisplay]].

This works on KDE Plasma 6, GNOME, Sway and Hyprland. On Sway and Hyprland, the owner of the PC has to agree to share it first. KDE before Plasma 6.8 allows it only to the Arch package of Zero Link.

## They stay

An extra display is like a monitor that stays plugged in. It keeps its size and its place when the link is lost, when another device looks at it, and when the app or the PC starts again. Only the PC adds and removes them, in Settings.

While Zero Link is closed, its extra displays are off and cost nothing. They come back when it opens. On Windows that needs Zero Link in **Program Files**, where setup puts it. Elsewhere Windows turns them on before the app.

## Size and shape

With [[controlTitle]] allowed, open [[viewOptions]] on the device that views. [[displaySize]] has 4:3 and 3:2 for tablets too, and [[fitDisplay]] takes what fits this device best. The display keeps it.

If only 16:9 is there on Windows, the driver was set up by something else. Press [[extraAddSizes]] in the settings of the PC.

!!! tip
    Over a [USB cable](cable), an extra display feels closest to a real one.
