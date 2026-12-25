# Port forwarding

Reach a database, a web page or anything else behind a server, as if it ran on this device.

![Three forwards](forwards)

## Make a forward

1. Open [[forwarding]] and choose [[newForward]].
2. Choose what to do and the server it goes through.
3. Save it and turn it on. The app shows the address to use.

## Three kinds

### Reach something behind a server

[[=forwardLocalHow]] For a PostgreSQL on the server itself, [[forwardTo]] is `localhost:5432`. Then point your program to the address that the app shows.

### Browse through a server

[[=forwardDynamicHow]] Useful for pages that only open in the network of the server.

### Let a server reach something here

[[=forwardRemoteHow]] For example, a page you develop here at `localhost:3000`.

## Ports

Leave the port empty and a free one is taken. If the one you typed is in use here, the app opens another and says which.

## Through a paired device

A paired device can take the place of the server, with [[forwardTitle]] allowed there. Then nothing has to be set up for SSH.
