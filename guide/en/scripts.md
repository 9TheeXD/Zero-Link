# Scripts for buttons

When a list of actions is not enough, a button of the [Macro Deck](macro-deck) can run a script with conditions, repeats and values from the PC.

## The first script

Add the action "Script" to a button and type:

```
if media().playing {
  volume("-10");
} else {
  player("play");
}
```

It makes the sound quieter if something plays, and starts playing otherwise. The language is [Rhai](https://rhai.rs/book/), which looks much like JavaScript and Rust.

## What a script can call

| Call | What it does |
|---|---|
| `keys("Ctrl+C")` | Presses keys |
| `text("Hello")` | Types text |
| `player("play")` | Plays or pauses. Also `"next"` and `"previous"`. |
| `volume(30)` | Sets the volume. Also `"+5"`, `"-5"` and `"mute"`. |
| `volume("+5", "chrome")` | The same for one program |
| `power("lock")` | Also `"sleep"`, `"restart"` and `"shutDown"`. The last two ask first. |
| `open("firefox", "--new-window")` | Opens a program, file, folder or website, with arguments if you like |
| `page("OBS")` | Goes to a page of the deck |
| `wait(0.5)` | Waits, in seconds |
| `load()` | Tells `cpu`, `gpu`, `memory` and `heat` |
| `media()` | Tells `playing`, `title`, `artist`, `volume` and `muted` |

Each call needs the same [permission](macro-deck#what-a-button-can-do) as the button for it. A value that the PC does not tell is `()`.

### Names of keys

`A` to `Z`, `0` to `9`, `F1` to `F24`, `Ctrl`, `Shift`, `Alt`, `Win`, `Enter`, `Esc`, `Tab`, `Space`, `Backspace`, `Insert`, `Delete`, `Home`, `End`, `PageUp`, `PageDown`, `Left`, `Right`, `Up`, `Down`, `PrintScreen`, `Pause`, `Menu`, `CapsLock`, `ScrollLock`, `Num0` to `Num9`, and the signs of the main keys such as `-`, `=`, `[`, `;` and `/`.

## More examples

Turn the volume down slowly:

```
for i in 0..6 {
  volume("-5");
  wait(1);
}
```

Lock the PC once its processor has little left to do. If that takes over 10 minutes, the script ends before:

```
while load().cpu != () && load().cpu > 15 {
  wait(10);
}
power("lock");
```

## Limits

- A script runs on the device with the deck. It can do what buttons can. It cannot open files there or use the network.
- It ends after 10 minutes, or when you choose [[deckStop]].
- It can be 16 KB long.
- If something is wrong, the app names the line.
