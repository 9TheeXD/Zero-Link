# A phone as camera and microphone

The programs of your PC see the phone or tablet as a camera and a microphone, for meetings, recordings or streams.

## Start it

From the phone:

1. Open the page of the computer.
2. Tap **Be the camera of …**. This turns on [[cameraTitle]] for that computer.
3. On the computer, agree with [[cameraUse]].

From the computer: turn on [[cameraTitle]] for it on the phone first, then choose [[cameraOpen]] on the page of the phone.

After that, choose the camera and the microphone named `Zero Link` in your program. The phone always says who uses it and stops with one tap. One computer at a time can have it.

## While it runs

The page on the computer has the camera and the microphone as separate switches, the front or back camera, the light, the resolution, and a button that turns the picture. You can close the page, and both go on until you choose [[cameraStop]].

## What the computer needs

| System | Camera | Microphone |
|---|---|---|
| Windows | Windows 11, and the app installed with its installer | [VB-CABLE](https://vb-audio.com/Cable/). Choose the microphone named `CABLE Output` in your program. |
| Linux | PipeWire. For programs that do not know it, [v4l2loopback](https://github.com/v4l2loopback/v4l2loopback) | PipeWire |

### Programs on Linux

- OBS: works right away.
- Firefox: some distributions need `media.webrtc.camera.allow-pipewire` turned on in `about:config`.
- Chrome: turn on `chrome://flags/#enable-webrtc-pipewire-camera`, or install v4l2loopback.
- Zoom and Discord: install v4l2loopback, then restart the PC.

## What the phone needs

- Android: you may leave the app while the camera runs.
- iPhone: Zero Link has to stay on the screen.
- iPad: Zero Link has to fill the whole screen, or iPadOS gives it no camera.

If no picture comes, the computer says why: another app has the camera, the permission is missing, or the device is too hot.
