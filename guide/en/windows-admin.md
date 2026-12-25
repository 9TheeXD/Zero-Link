# Administrator questions of Windows

Windows keeps its administrator questions, programs that run as administrator and the lock screen away from other apps. This switch lets a device you trust use them.

## Turn it on

1. Install Zero Link [with its installer](install#windows) in the folder it suggests, inside Program Files.
2. Allow at least one device to see and control this PC.
3. Open **Settings** and turn on [[guardTitle]].
4. Agree to the question of Windows and to the one of Zero Link.

It installs a small Windows service. Turning it off removes the service.

## Which devices may

The devices that could control the PC when you turned it on are listed there by name. A device that you allow later has to be added with [[guardAlso]].

## Use it from the other device

When a protected screen comes up, the other device asks before anything is sent there. Go on only if you expected it. Every protected screen asks anew.

!!! warning
    Whoever holds an allowed device can do everything on this PC that an administrator can. Leave this off if you do not need it.

## After a restart

Sign in at the PC itself once. Zero Link starts after that, so before it no other device can reach the lock screen.
