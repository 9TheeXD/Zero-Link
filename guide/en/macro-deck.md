# Macro Deck

Your own buttons on a phone, a tablet or another PC. Each does something on a Windows or Linux PC.

![A deck with fifteen places](deck)

## Open it

On the page of a linked computer, choose [[deckOpen]]. The deck is kept on the device that shows it and works for all your computers.

## Make a button

1. Tap the pencil, then an empty place.
2. Give the button a name, an icon and a colour.
3. Choose [[deckAddAct]]. A button can do several things, one after the other.
4. Choose [[save]].

![A button that does two things](deck-edit)

In the same view, hold a button and drag it to move it.

## What a button can do

| Action | Example | Permission on the PC |
|---|---|---|
| Press keys | <kbd>Ctrl</kbd> <kbd>S</kbd>, up to 8 keys together | [[controlTitle]] |
| Type text | An address or a greeting | [[controlTitle]] |
| Music and video | Play or pause, next, previous | [[mediaTitle]] |
| Volume | 30 %, 5 % louder, mute, for all sound or one program | [[mediaTitle]] |
| Lock and power | Lock, sleep, restart, shut down | [[systemTitle]] |
| Open | A program, a file, a folder or a website | [[terminalTitle]] |
| Go to a page | Another page of the deck | None |
| Wait | Up to 600 seconds | None |
| Script | [Conditions and repeats](scripts) | That of what it does |

Restart and shut down ask before they happen.

## Pages

A deck has up to 50 pages. [[deckGrid]] sets how many buttons are side by side (2 to 8) and how many rows fit on the screen.

### A page for a program

Under [[deckEditPage]], name a program. The page then comes up by itself while that program is in front on the PC. It needs [[systemTitle]] and works on Windows, KDE Plasma, Hyprland, Sway and X11. GNOME on Wayland does not tell other apps which program is in front.

## Share a deck

[[deckExport]] writes the deck to a file, and [[deckImport]] reads one. You see what every button does before anything is kept.

!!! warning
    Buttons can type and open programs, so a deck from someone else can do anything on your PC. Keep it only if you trust where it is from.
