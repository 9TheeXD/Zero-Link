# Links from outside

Reach your devices when you are not at home. This is off until you turn it on, and only paired devices can use it.

## Turn it on

1. On the device you want to reach, open **Settings** and turn on [[outsideTitle]].
2. Read what it says below. "Ready" means that the router opened a port.
3. Link the two devices once at home, so that the other one learns the address.

From then on the other device can connect from any network while Zero Link is open on the first one.

## When the address changes

Many providers give a home a new address now and then. Link the two once more at home, and the new address is known.

## If it cannot work

The app says why:

| What it says | What helps |
|---|---|
| The connection has no address of its own (CGNAT, or a second router) | A VPN, see below |
| The router opens no port | Turn on UPnP in the settings of the router, or use a VPN |
| It works only with IPv6 | Fine if the other network has IPv6, otherwise a VPN |

## With a VPN

Install a VPN such as [Tailscale](https://tailscale.com/download) or [WireGuard](https://www.wireguard.com/install/) on both devices and turn it on. Link them once at home. After that they reach each other as if they were in the same network. [[outsideTitle]] can stay off.

## What a stranger sees

- Pairing is impossible from outside, with a code or without.
- Only a device you paired gets an answer. Anyone else gets none.
- No server takes part. The address is told only to your paired devices.
- The port is closed when you turn this off or quit the app.
