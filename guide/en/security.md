# Security and privacy

What protects your devices, and what the app never does.

## The link

- Everything between two devices is encrypted with TLS 1.3, over QUIC.
- Each device has a certificate of its own. Pairing makes the two remember each other's fingerprint, and nothing else gets in.
- The six digits are checked with SPAKE2, so nobody who listens can learn them. Three wrong tries lock them.
- The link goes straight from one device to the other. There is no server in between and no account.

## Who may do what

- Being paired allows nothing. Every [permission](permissions) is off until you turn it on.
- A device says who sees or controls it, with a way to end it at once.
- [[outsideTitle]] is off at first. Even when it is on, only paired devices get an answer.
- On Windows the firewall is opened for this app only, and only for your local network until you turn on [[outsideTitle]].

## Secrets

- Passwords, private keys and saved servers are in one encrypted file. Its key is in the keystore of the system.
- The app does not show a saved password or private key again.
- What a password manager marks as secret is not sent with the clipboard.

## Data

The app does not collect anything. There are no ads, no tracking and no reports about how you use it. It asks GitHub at most once a day whether there is a newer version. The [privacy policy](https://zerolink.yumistack.net/privacy/) has every detail.

## The code

Zero Link is open source under the MIT licence. Read it, or report a problem, on [GitHub](https://github.com/9TheeXD/Zero-Link).
