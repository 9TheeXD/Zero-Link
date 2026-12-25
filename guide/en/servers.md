# SSH servers

Save a server once and open it with one tap. Zero Link works with any SSH server and installs nothing on it.

![The saved servers](servers)

## Connect without saving

Type `user@host` in the field at the top and press <kbd>Enter</kbd>. Add `:port` if it is not 22.

## Save a server

Choose [[newHost]].

![The form for a new server](server-new)

- [[hostAddress]]: a name or an IP address. [[addAddress]] adds more, for example one for home and one for outside. They are tried in turn.
- [[password]]: leave it empty to be asked each time.
- [[key]]: one of your [SSH keys](ssh-keys). At first it is that of this device.
- [[group]] and [[tags]]: to find it again.

On the first connection, compare the [fingerprint](ssh-keys#trusted-servers) of the server.

## Groups

[[groupHow]] A group can hold other groups.

## More settings

- [[jump]]: for a server you can only reach from another one. Several in a row are possible.
- [[proxy]]: SOCKS5 or HTTP.
- [[startup]]: a command that runs after each login, such as `cd /srv/app`.
- [[keeper]]: see [when the connection drops](terminal#when-the-connection-drops).
- [[variables]]: one per line, for example `LANG=en_US.UTF-8`. The server has to accept them.

## Bring your servers along

[[importHosts]] reads an SSH config file, usually `~/.ssh/config`, with its addresses, users, keys and jump servers. You see what is in it before anything is saved, and which lines Zero Link has no setting for.

## Paired devices

A paired device is there too. With [[terminalTitle]] allowed, its terminal opens without a port and without a password, because it runs inside the link.
