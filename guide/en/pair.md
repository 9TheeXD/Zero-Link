# Pair two devices

Pairing introduces two devices to each other. It is done once, and both have to be in the same network.

## With a QR code

1. Open Zero Link on both devices.
2. On one of them choose [[showCode]].
3. On the other choose [[enterCode]], then [[scanInstead]], and point the camera at the code. The camera app of the phone can scan it too.

![A PC that shows its pairing code](pair)

## With six digits

For devices without a camera.

1. On one device choose [[showCode]]. It shows six digits.
2. On the other, the first one is listed under [[foundNearby]]. Choose [[pair]] beside it.
3. Type the six digits.

A code is good for 5 minutes. After three wrong tries the digits are locked, and [[newCode]] makes new ones.

## If the device is not in the list

Some networks keep devices from finding each other. Choose [[enterCode]] and then [[useAddress]], and type what the other device shows, for example `192.168.1.20:53124`. The number after the colon belongs to it and differs on every device.

## After pairing

- The devices link by themselves whenever both have Zero Link open.
- Neither may do anything yet. [Permissions](permissions) are turned on for each device separately.
- The page of a device shows how it is connected ([[wayNetwork]], [[wayCable]] or [[wayInternet]]) and how long a message takes there and back.

## Give a device a name

Tap the pencil beside the name of this device. Your other devices see this name. Leave it empty to use the name the system has.

## Forget a device

Open its page and choose [[forget]]. It is disconnected at once and loses all permissions. To link again, pair again.
