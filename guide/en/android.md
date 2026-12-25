# See and control an Android device

Android asks its owner before it shows the screen, and lets apps tap only with extra help.

## See the screen

1. On the Android device, open the page of the other device and turn on [[viewTitle]].
2. Keep Zero Link open there.
3. On the other device, choose [[viewScreen]]. Android asks, and its owner agrees.

Sound of apps comes along from Android 10 on. Android asks about recording audio for that. The microphone stays off.

While someone sees the screen, a notification says who, with a button to stop.

## Control it with Shizuku

[Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) is a free app that passes on the right to tap and type, without root. Turn on [[controlTitle]] and choose [[shellSetUp]]. The app takes you through these steps:

1. Install Shizuku from Google Play.
2. Open Android's settings > About phone and tap "Build number" 7 times.
3. Be on Wi-Fi. Under System > Developer options, turn on "Wireless debugging".
4. Open Shizuku, allow its notifications and choose "Pairing" under "Start via Wireless debugging". In Developer options, tap "Wireless debugging" itself, then "Pair device with pairing code", and type the 6 digits into the notification of Shizuku.
5. In Shizuku, tap "Start" and wait until it says that it is running.
6. Go back to Zero Link and tap [[shellAsk]].

After each restart of the device, only turn on Wireless debugging and tap "Start" in Shizuku again.

### Android 10 or older, or no Wi-Fi

Turn on "USB debugging" in Developer options, plug the device into a computer with adb, and run the command that Shizuku shows under "Start by connecting to a computer".

### It runs, but taps do nothing

Some makers have one more switch in Developer options:

- Xiaomi: "USB debugging (Security settings)"
- OPPO, realme and OnePlus: "Disable permission monitoring"

## Control it without Shizuku

The file [Android-Control](install#the-full-version-android-control) uses Android's accessibility service instead. If Android says "Restricted setting", open App info of Zero Link, tap **⋮** in the corner and choose "Allow restricted settings".

## Gestures

- Tap: tap there. Hold: long press.
- Tap with two fingers: Back.
- Hold, then slide: drag.
- Slide with two fingers: scroll.

The toolbar has Back, Home and Recent apps.

!!! note
    Letters that Android has no key for, such as Thai ones, are typed through the clipboard of the device when you use Shizuku. What was copied there is lost.
