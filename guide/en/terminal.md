# The terminal

Sessions on servers and paired devices, side by side, on every screen size.

## Tabs and split view

Every session is a tab. On a window at least 840 pixels wide, [[split]] at the end of the tabs shows up to four at once.

## Copy and paste

- With a mouse: drag to select, or click and then click with <kbd>Shift</kbd>. A right click opens the menu.
- With keys: <kbd>Shift</kbd> with the arrows, <kbd>Home</kbd> or <kbd>End</kbd>. Add <kbd>Ctrl</kbd> to go by words.
- <kbd>Ctrl</kbd> <kbd>Shift</kbd> with <kbd>C</kbd> copies, with <kbd>V</kbd> pastes, and with <kbd>A</kbd> selects everything. <kbd>Ctrl</kbd> <kbd>A</kbd> alone goes to the shell.

Before several lines are pasted, the app shows them and asks, because each may run as a command.

## By touch

- Hold, then drag: arrow keys.
- Double tap: Tab.
- Hold and let go: select, copy, paste.
- Pinch: text size.

The keys that a phone keyboard lacks are in [bars and a panel](keys-on-screen).

## Suggestions

While you type, the app shows commands you ran before. <kbd>Ctrl</kbd> <kbd>Shift</kbd> <kbd>Space</kbd> or a tap fills one in. They are kept encrypted on this device, and passwords that a program asks for are never read. [[suggestCommands]] in **Settings** turns this off, and [[forgetCommands]] empties the list.

## When the connection drops

The session connects again by itself and says what became of your programs:

- On a server with tmux or screen, they keep running. Zero Link uses them only if they are already there and leaves your own sessions and settings alone. [[keeper]] in the settings of the server chooses which one, or none.
- On a paired device they keep running too.
- Otherwise a new shell opens, and what was running has ended.
