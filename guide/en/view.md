# See a screen

The picture and the sound of another device, on this one.

## Open it

1. On the device to be seen, turn on [[viewTitle]] for this device.
2. Here, choose that device and tap [[viewScreen]].

A computer shows its screen at once. A phone or tablet asks its owner every time, and only while Zero Link is open there. See [Android](android) and [iPhone and iPad](iphone).

![A PC seen from a tablet](screen)

One device at a time can see a display. On Windows and Linux, several devices can each see a different one.

## Choose a display

If the other device has several displays, [[chooseDisplay]] in the toolbar lists them. [Extra ones](extra-displays) are added on that PC.

## Picture and sound

Open [[viewOptions]] in the toolbar.

![The choices for picture and sound](quality)

| Setting | Choices | At first |
|---|---|---|
| [[pictureSize]] | Up to 1280, 1920, 2560 or 3840 pixels | 1920 |
| [[pictureRate]] | 30, 60, 90 or 120 Hz | 60 |
| [[pictureQuality]] | 5, 15, 40 or 80 Mbps | 15 |
| [[videoFormat]] | [[videoAutomatic]], H.264, HEVC | [[videoAutomatic]] |
| [[soundQuality]] | 64, 128 or 256 kbps | 128 |

More looks better and needs a faster link. HEVC gives the same picture with less data, if the graphics chips of both devices know it. If anything about it fails, the app goes on in H.264.

The speaker button in the toolbar turns the sound off and on.

## Change the display over there

With [[controlTitle]] allowed, the same page also changes the size and the refresh rate of the display itself, or fits it to this device with [[fitDisplay]]. When you stop viewing, it goes back to how it was. An [extra display](extra-displays) keeps its size. On Linux this works for extra displays only.

## Zoom

Pinch with two fingers on the screen or on a touchpad. With a mouse, hold <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>Shift</kbd> and turn the wheel, or press <kbd>+</kbd>, <kbd>-</kbd> or <kbd>0</kbd>. Only the picture here gets larger. The screen over there stays as it is.

Under [[inputOptions]] you choose how the zoomed picture moves:

- [[followEdge]]. This is how it is at first.
- [[followCentre]].
- [[followOff]].

## The toolbar

Under [[more]] you choose the side of the toolbar: left, top, right or bottom. The arrow at its end hides it. A small arrow stays at that edge. Tap it to bring the toolbar back.

## Full screen and speed

[[fullScreen]] hides everything but the picture. [[showSpeed]], under [[more]], adds a line with the pictures per second, the data, and the delay of network and decoding. The second line has the longest round trip of the last second and how much of the sound got lost.

If the picture stutters, look at that line while it does. A long round trip or lost sound means that the network holds things up. If both stay low, look for the cause on the computer that shares.
