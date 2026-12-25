//! X11 has no clipboard, only a program that owns the text or picture and hands it to those who ask.
use super::{Copied, MAX, MAX_PICTURE, Watcher, is_picture, once};
use anyhow::{Result, ensure};
use std::{
    sync::{Arc, Mutex, PoisonError},
    thread,
    time::{Duration, Instant},
};
use x11rb::{
    COPY_DEPTH_FROM_PARENT, CURRENT_TIME, NONE, atom_manager,
    connection::{Connection, RequestConnection as _},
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
        PICTURE: b"image/png",
        SECRET: b"x-kde-passwordManagerHint",
        ZERO_LINK_CLIPBOARD,
    }
}

pub struct Clipboard(Arc<Shared>);

struct Shared {
    connection: RustConnection,
    window: Window,
    atoms: Atoms,
    /// What this program hands out while it is the owner.
    own: Mutex<Copied>,
    /// Offered beside it.
    marks: Vec<Atom>,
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

    pub fn write(&self, copy: &Copied) -> Result<()> {
        let Shared {
            connection,
            window,
            atoms,
            own,
            ..
        } = &*self.0;
        if let Copied::Picture(png) = copy {
            // shortcut: it goes to other programs in one piece, which X servers take up to 16 MB of;
            // hand it out in parts (INCR) if larger ones are missed on X11.
            let most = connection.maximum_request_bytes() - 64;
            ensure!(png.len() <= most, "too large for X11");
        }
        *own.lock().unwrap_or_else(PoisonError::into_inner) = copy.clone();
        connection.set_selection_owner(*window, atoms.CLIPBOARD, CURRENT_TIME)?;
        let owner = connection.get_selection_owner(atoms.CLIPBOARD)?.reply()?;
        ensure!(owner.owner == *window, "another program took the clipboard");
        Ok(())
    }
}

/// Browsers pack a picture only when somebody asks for it.
const PATIENCE: Duration = Duration::from_secs(10);

pub fn now() -> Result<Option<Copied>> {
    let shared = Shared::new()?;
    shared.ask(shared.atoms.TARGETS)?;
    let (watcher, told) = once();
    let (mut incoming, since) = (None, Instant::now());
    loop {
        shared.connection.flush()?;
        match shared.connection.poll_for_event()? {
            Some(event) => shared.handle(event, &watcher, &mut incoming)?,
            None => thread::sleep(Duration::from_millis(2)),
        }
        if let Ok(copy) = told.try_recv() {
            return Ok(copy);
        }
        ensure!(since.elapsed() < PATIENCE, "it does not answer");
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
            connection,
            window,
            atoms,
            own: Mutex::new(Copied::Text(String::new())),
            marks: Vec::new(),
        })
    }

    fn ask(&self, target: Atom) -> Result<()> {
        let (clipboard, property) = (self.atoms.CLIPBOARD, self.atoms.ZERO_LINK_CLIPBOARD);
        self.connection.convert_selection(
            self.window,
            clipboard,
            target,
            property,
            CURRENT_TIME,
        )?;
        Ok(())
    }

    /// `incoming` is what comes in parts, and as what.
    fn handle(
        &self,
        event: Event,
        watcher: &Watcher,
        incoming: &mut Option<(Atom, Vec<u8>)>,
    ) -> Result<()> {
        let atoms = &self.atoms;
        let max = |kind| {
            if kind == atoms.PICTURE {
                MAX_PICTURE
            } else {
                MAX
            }
        };
        let tell = |kind, bytes: Vec<u8>| {
            let copy = if kind == atoms.PICTURE {
                is_picture(&bytes).then_some(Copied::Picture(bytes))
            } else {
                let text = String::from_utf8(bytes).ok().filter(|t| t.len() <= MAX);
                text.map(|text| Copied::Text(text.replace("\r\n", "\n")))
            };
            (watcher.changed)(copy);
        };
        match event {
            Event::XfixesSelectionNotify(e) if e.owner != self.window => {
                *incoming = None;
                if e.owner != NONE && (watcher.wanted)() {
                    self.ask(atoms.TARGETS)?;
                } else {
                    (watcher.changed)(None);
                }
            }
            Event::SelectionNotify(e) if e.property == NONE => (watcher.changed)(None),
            Event::SelectionNotify(e) => {
                let answer = self.take(e.property, max(e.target))?;
                if answer.type_ == atoms.INCR {
                    *incoming = Some((e.target, Vec::new()));
                } else if e.target == atoms.UTF8_STRING || e.target == atoms.PICTURE {
                    tell(e.target, answer.value);
                } else {
                    let kinds: Vec<_> = answer.value32().into_iter().flatten().collect();
                    let known = [atoms.UTF8_STRING, atoms.PICTURE];
                    match known.iter().find(|kind| kinds.contains(kind)) {
                        Some(kind) if !kinds.contains(&atoms.SECRET) => self.ask(*kind)?,
                        _ => (watcher.changed)(None),
                    }
                }
            }
            Event::PropertyNotify(e) if e.state == Property::NEW_VALUE => {
                if let Some((kind, mut bytes)) = incoming.take() {
                    let part = self.take(e.atom, max(kind))?;
                    if part.value.is_empty() {
                        tell(kind, bytes);
                    } else if bytes.len() > max(kind) {
                        (watcher.changed)(None);
                    } else {
                        bytes.extend(part.value);
                        *incoming = Some((kind, bytes));
                    }
                }
            }
            Event::SelectionRequest(e) => self.hand_out(&e)?,
            _ => {}
        }
        Ok(())
    }

    fn take(&self, property: Atom, max: usize) -> Result<GetPropertyReply> {
        // In units of four bytes. A longer one stays there, until the next takes its place.
        let length = max as u32 / 4 + 1;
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
        let own = self.own.lock().unwrap_or_else(PoisonError::into_inner);
        let (bytes, kinds) = match &*own {
            Copied::Text(text) => (text.as_bytes(), &[atoms.UTF8_STRING, atoms.TEXT_PLAIN][..]),
            Copied::Picture(png) => (&png[..], &[atoms.PICTURE][..]),
        };
        let mut done = true;
        if target == atoms.TARGETS {
            let targets = [&[atoms.TARGETS], kinds, &self.marks].concat();
            self.connection.change_property32(
                PropMode::REPLACE,
                to,
                property,
                AtomEnum::ATOM,
                &targets,
            )?;
        } else if kinds.contains(&target) {
            // In one piece: every X server of this century takes 16 MB.
            self.connection
                .change_property8(PropMode::REPLACE, to, property, target, bytes)?;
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
    use std::sync::mpsc;

    #[test]
    #[ignore = "needs an X11 desktop"]
    fn secrets_and_copies_without_text_are_not_read() {
        let watcher = |told: mpsc::Sender<Option<Copied>>| Watcher {
            wanted: Box::new(|| true),
            changed: Box::new(move |text| drop(told.send(text))),
        };
        let (sender, told) = mpsc::channel();
        let _watching = Clipboard::open(watcher(sender)).unwrap();
        let next = || told.recv_timeout(Duration::from_secs(5)).unwrap();
        for (secret, text) in [(true, true), (false, false), (false, true)] {
            let mut shared = Shared::new().unwrap();
            if secret {
                shared.marks.push(shared.atoms.SECRET);
            }
            if !text {
                // Kinds that nobody knows.
                shared.atoms.UTF8_STRING = shared.atoms.INCR;
            }
            let other = Clipboard::start(shared, watcher(mpsc::channel().0)).unwrap();
            other.write(&Copied::Text("password".into())).unwrap();
            assert_eq!(next().is_some(), text && !secret);
            assert_eq!(now().unwrap().is_some(), text && !secret);
        }
    }
}
