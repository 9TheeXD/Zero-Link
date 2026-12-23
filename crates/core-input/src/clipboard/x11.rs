//! X11 has no clipboard, only a program that owns the text and hands it to those who ask.
use super::{MAX, Watcher};
use anyhow::{Result, ensure};
use std::{
    sync::{Arc, Mutex, PoisonError},
    thread,
};
use x11rb::{
    COPY_DEPTH_FROM_PARENT, CURRENT_TIME, NONE, atom_manager,
    connection::Connection,
    protocol::{
        Event,
        xfixes::{ConnectionExt as _, SelectionEventMask},
        xproto::*,
    },
    rust_connection::RustConnection,
    wrapper::ConnectionExt as _,
};

atom_manager! {
    Atoms: AtomsCookie {
        CLIPBOARD,
        TARGETS,
        INCR,
        UTF8_STRING,
        TEXT_PLAIN: b"text/plain;charset=utf-8",
        SECRET: b"x-kde-passwordManagerHint",
        ZERO_LINK_CLIPBOARD,
    }
}

pub struct Clipboard(Arc<Shared>);

struct Shared {
    connection: RustConnection,
    window: Window,
    atoms: Atoms,
    /// What this program hands out while it is the owner, and as what.
    text: Mutex<String>,
    kinds: Vec<Atom>,
}

impl Clipboard {
    pub fn open(watcher: Watcher) -> Result<Self> {
        Self::start(Shared::new()?, watcher)
    }

    fn start(shared: Shared, watcher: Watcher) -> Result<Self> {
        let shared = Arc::new(shared);
        let running = shared.clone();
        let thread = thread::Builder::new().name("clipboard".into());
        thread.spawn(move || {
            let mut incoming = None;
            while let Ok(event) = running.connection.wait_for_event() {
                let handled = running.handle(event, &watcher, &mut incoming);
                if handled.is_err() || running.connection.flush().is_err() {
                    return;
                }
            }
        })?;
        Ok(Self(shared))
    }

    pub fn write(&self, text: &str) -> Result<()> {
        let Shared {
            connection,
            window,
            atoms,
            text: own,
            ..
        } = &*self.0;
        *own.lock().unwrap_or_else(PoisonError::into_inner) = text.into();
        connection.set_selection_owner(*window, atoms.CLIPBOARD, CURRENT_TIME)?;
        let owner = connection.get_selection_owner(atoms.CLIPBOARD)?.reply()?;
        ensure!(owner.owner == *window, "another program took the clipboard");
        Ok(())
    }
}

impl Shared {
    fn new() -> Result<Self> {
        let (connection, screen) = x11rb::connect(None)?;
        let atoms = Atoms::new(&connection)?.reply()?;
        let window = connection.generate_id()?;
        let root = connection.setup().roots[screen].root;
        let events = CreateWindowAux::new().event_mask(EventMask::PROPERTY_CHANGE);
        let kind = WindowClass::INPUT_OUTPUT;
        let depth = COPY_DEPTH_FROM_PARENT;
        connection.create_window(depth, window, root, 0, 0, 1, 1, 0, kind, 0, &events)?;
        connection.xfixes_query_version(5, 0)?.reply()?;
        let new_owner = SelectionEventMask::SET_SELECTION_OWNER;
        let clipboard = atoms.CLIPBOARD;
        let select = connection.xfixes_select_selection_input(window, clipboard, new_owner)?;
        select.check()?;
        Ok(Self {
            kinds: vec![atoms.TARGETS, atoms.UTF8_STRING, atoms.TEXT_PLAIN],
            connection,
            window,
            atoms,
            text: Mutex::default(),
        })
    }

    /// `incoming` is a text that comes in parts.
    fn handle(
        &self,
        event: Event,
        watcher: &Watcher,
        incoming: &mut Option<Vec<u8>>,
    ) -> Result<()> {
        let atoms = &self.atoms;
        let ask = |target| {
            let property = atoms.ZERO_LINK_CLIPBOARD;
            let clipboard = atoms.CLIPBOARD;
            let ask = self.connection.convert_selection(
                self.window,
                clipboard,
                target,
                property,
                CURRENT_TIME,
            );
            ask.map(drop)
        };
        let tell = |text: Vec<u8>| {
            let text = String::from_utf8(text).ok().filter(|t| t.len() <= MAX);
            (watcher.changed)(text.map(|text| text.replace("\r\n", "\n")));
        };
        match event {
            Event::XfixesSelectionNotify(e) if e.owner != self.window => {
                *incoming = None;
                if e.owner != NONE && (watcher.wanted)() {
                    ask(atoms.TARGETS)?;
                } else {
                    (watcher.changed)(None);
                }
            }
            Event::SelectionNotify(e) if e.property == NONE => (watcher.changed)(None),
            Event::SelectionNotify(e) => {
                let answer = self.take(e.property)?;
                if answer.type_ == atoms.INCR {
                    *incoming = Some(Vec::new());
                } else if e.target == atoms.UTF8_STRING {
                    tell(answer.value);
                } else {
                    let kinds: Vec<_> = answer.value32().into_iter().flatten().collect();
                    if kinds.contains(&atoms.UTF8_STRING) && !kinds.contains(&atoms.SECRET) {
                        ask(atoms.UTF8_STRING)?;
                    } else {
                        (watcher.changed)(None);
                    }
                }
            }
            Event::PropertyNotify(e) if e.state == Property::NEW_VALUE => {
                if let Some(mut text) = incoming.take() {
                    let part = self.take(e.atom)?;
                    if part.value.is_empty() {
                        tell(text);
                    } else if text.len() > MAX {
                        (watcher.changed)(None);
                    } else {
                        text.extend(part.value);
                        *incoming = Some(text);
                    }
                }
            }
            Event::SelectionRequest(e) => self.hand_out(&e)?,
            _ => {}
        }
        Ok(())
    }

    fn take(&self, property: Atom) -> Result<GetPropertyReply> {
        // In units of four bytes. A longer one stays there, until the next takes its place.
        let length = MAX as u32 / 4 + 1;
        let answer =
            self.connection
                .get_property(true, self.window, property, AtomEnum::ANY, 0, length)?;
        Ok(answer.reply()?)
    }

    fn hand_out(&self, request: &SelectionRequestEvent) -> Result<()> {
        let atoms = &self.atoms;
        let (to, target) = (request.requestor, request.target);
        // Old programs leave it out.
        let property = if request.property == NONE {
            target
        } else {
            request.property
        };
        let mut done = true;
        if target == atoms.TARGETS {
            self.connection.change_property32(
                PropMode::REPLACE,
                to,
                property,
                AtomEnum::ATOM,
                &self.kinds,
            )?;
        } else if target == atoms.UTF8_STRING || target == atoms.TEXT_PLAIN {
            let text = self.text.lock().unwrap_or_else(PoisonError::into_inner);
            // In one piece: every X server of this century takes 16 MB.
            self.connection.change_property8(
                PropMode::REPLACE,
                to,
                property,
                target,
                text.as_bytes(),
            )?;
        } else {
            done = false;
        }
        let answer = SelectionNotifyEvent {
            response_type: SELECTION_NOTIFY_EVENT,
            sequence: 0,
            time: request.time,
            requestor: to,
            selection: request.selection,
            target,
            property: if done { property } else { NONE },
        };
        self.connection
            .send_event(false, to, EventMask::NO_EVENT, answer)?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{sync::mpsc, time::Duration};

    #[test]
    #[ignore = "needs an X11 desktop"]
    fn secrets_and_copies_without_text_are_not_read() {
        let watcher = |told: mpsc::Sender<Option<String>>| Watcher {
            wanted: Box::new(|| true),
            changed: Box::new(move |text| drop(told.send(text))),
        };
        let (sender, told) = mpsc::channel();
        let _watching = Clipboard::open(watcher(sender)).unwrap();
        let next = || told.recv_timeout(Duration::from_secs(5)).unwrap();
        for (secret, text) in [(true, true), (false, false), (false, true)] {
            let mut shared = Shared::new().unwrap();
            if secret {
                shared.kinds.push(shared.atoms.SECRET);
            }
            if !text {
                shared.kinds.retain(|kind| *kind == shared.atoms.TARGETS);
            }
            let other = Clipboard::start(shared, watcher(mpsc::channel().0)).unwrap();
            other.write("password").unwrap();
            assert_eq!(next().is_some(), text && !secret);
        }
    }
}
