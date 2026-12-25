# Control a PC without its screen

Music, volume, load and power of a Windows or Linux PC, from any other device.

![The page of a PC with music, load and power](computer)

## Set it up

On the PC, turn on [[mediaTitle]], [[systemTitle]] or both for the other device. There, open the page of the PC and choose [[computerOpen]].

## Music and volume

Play, pause, skip and move within what is playing. Below are the main volume and the volume of each program that makes a sound. On Linux the volume needs `pactl`.

## How busy it is

Processor, graphics card, memory, temperatures, network and disk. What the system does not tell is left out. Nothing is read while no device has this page open.

## Lock, sleep, restart, shut down

The page shows what works on that PC without a password. [[powerRestart]] and [[powerOff]] ask first, on the device you hold.

On Linux, locking needs a screen locker that listens to logind, such as those of KDE and GNOME, or hypridle.

## Wake it up

From Windows, Linux and Android you can start a PC that is off or asleep.

1. Turn on Wake-on-LAN in the BIOS of the PC and in the settings of its network card.
2. Turn on [[systemTitle]] for the other device and link the two once.
3. When the PC is off, its page there has the button [[wake]].

Both have to be in the same network. An iPhone or iPad cannot do it, because Apple does not let ordinary apps send to the whole network.
