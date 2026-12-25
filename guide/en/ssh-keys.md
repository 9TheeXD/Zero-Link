# SSH keys and trust

Log in without a password, and know that you talk to the right server.

## Make a key

1. Open [[keychain]] and choose [[newKey]]. It makes an Ed25519 key.
2. Choose [[copyPublicKey]].
3. On the server, add it as a line to `~/.ssh/authorized_keys`.
4. Choose the key in the settings of the server.

Every device also has a key of its own, which is used if you choose none.

## Import a key

[[importKey]] takes a private key as a file or as text. If it has a passphrase, type it once. The file itself is left as it is.

## How they are kept

Keys, passwords and saved servers are in one encrypted file. The key to that file is in the keystore of the system. The app never shows a private key or a password again. On Linux this needs a keyring such as GNOME Keyring or KWallet.

## Trusted servers

On the first connection the app shows the fingerprint of the server. Compare it with the one from whoever runs the server, then choose [[trustAccept]].

If the key of a server has changed, the app stops and shows both. That happens after a server was installed anew, but also when someone is in between. Ask whoever runs it before you choose [[trustReplace]].

**Settings** > [[knownHostsOpen]] lists them all. A server you remove there is asked about again.
