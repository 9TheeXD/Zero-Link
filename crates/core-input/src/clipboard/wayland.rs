//! Over the data-control protocol, which KDE, Hyprland, Sway and others have.
use super::{Copied, MAX, MAX_PICTURE, Watcher, is_picture, once};
use anyhow::{Context, Result, bail};
use std::{
    collections::HashMap,
    io::{PipeWriter, Read},
    os::fd::AsFd,
    sync::mpsc,
    thread,
    time::Duration,
};
use wayland_client::{
    Connection, Dispatch, EventQueue, Proxy, QueueHandle,
    backend::ObjectId,
    delegate_noop, event_created_child,
    globals::{GlobalListContents, registry_queue_init},
    protocol::{wl_registry::WlRegistry, wl_seat::WlSeat},
};
use wayland_protocols::ext::data_control::v1::client as ext;
use wayland_protocols_wlr::data_control::v1::client as wlr;
use wl_clipboard_rs::{
    copy::{MimeType, Options, Source},
    paste,
};

/// The same text under several names, the clearest first.
const TEXTS: [&str; 4] = [
    "text/plain;charset=utf-8",
    "UTF8_STRING",
    "text/plain",
    "TEXT",
];
const PICTURE: &str = "image/png";
const SECRET: &str = "x-kde-passwordManagerHint";
/// Longest wait for the program that has the text.
const PATIENCE: Duration = Duration::from_secs(2);
/// Browsers pack a picture only when somebody asks for it.
const PICTURE_PATIENCE: Duration = Duration::from_secs(10);

pub fn supported() -> bool {
    if std::env::var_os("WAYLAND_DISPLAY").is_none() {
        return false;
    }
    let kinds = paste::get_mime_types(paste::ClipboardType::Regular, paste::Seat::Unspecified);
    matches!(kinds, Ok(_) | Err(paste::Error::ClipboardEmpty))
}

pub fn write(copy: &Copied) -> Result<()> {
    let (bytes, kind) = match copy {
        Copied::Text(text) => (text.as_bytes(), MimeType::Text),
        Copied::Picture(png) => (&png[..], MimeType::Specific(PICTURE.into())),
    };
    Ok(Options::new().copy(Source::Bytes(bytes.into()), kind)?)
}

struct State {
    /// Not told of what was copied before while it is None.
    watcher: Option<Watcher>,
    /// What each offer can be read as.
    offers: HashMap<ObjectId, Vec<String>>,
}

/// `watcher` is told at once what is copied now.
fn connect(watcher: Option<Watcher>) -> Result<(EventQueue<State>, State)> {
    let connection = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<State>(&connection)?;
    let handle = queue.handle();
    let seat: WlSeat = globals.bind(&handle, 1..=1, ())?;
    if let Ok(manager) = globals
        .bind::<ext::ext_data_control_manager_v1::ExtDataControlManagerV1, _, _>(&handle, 1..=1, ())
    {
        manager.get_data_device(&seat, &handle, ());
    } else {
        let manager: wlr::zwlr_data_control_manager_v1::ZwlrDataControlManagerV1 =
            globals.bind(&handle, 1..=1, ())?;
        manager.get_data_device(&seat, &handle, ());
    }
    let mut state = State {
        watcher,
        offers: HashMap::new(),
    };
    queue.roundtrip(&mut state)?;
    Ok((queue, state))
}

pub fn now() -> Result<Option<Copied>> {
    let (watcher, told) = once();
    connect(Some(watcher))?;
    Ok(told.try_recv()?)
}

pub fn watch(watcher: Watcher) -> Result<()> {
    let (mut queue, mut state) = connect(None)?;
    state.watcher = Some(watcher);
    let thread = thread::Builder::new().name("clipboard".into());
    thread.spawn(move || while queue.blocking_dispatch(&mut state).is_ok() {})?;
    Ok(())
}

impl State {
    fn selected(
        &mut self,
        offer: Option<ObjectId>,
        connection: &Connection,
        receive: impl Fn(String, &PipeWriter),
    ) {
        let kinds = offer.and_then(|offer| self.offers.remove(&offer));
        let Some(watcher) = &self.watcher else {
            return;
        };
        let read = || -> Result<Copied> {
            let kinds = kinds.context("nothing is copied")?;
            if kinds.iter().any(|kind| kind == SECRET) {
                bail!("a secret");
            }
            let mut known = TEXTS.iter().chain([&PICTURE]);
            let kind = known.find(|known| kinds.iter().any(|k| k == *known));
            let kind = *kind.context("no text or picture")?;
            let (max, patience) = match kind {
                PICTURE => (MAX_PICTURE, PICTURE_PATIENCE),
                _ => (MAX, PATIENCE),
            };
            let (pipe, end) = std::io::pipe()?;
            receive(kind.into(), &end);
            connection.flush()?;
            drop(end);
            let (sender, text) = mpsc::channel();
            // A thread, because a program that hangs would hang the read.
            thread::spawn(move || {
                let mut bytes = Vec::new();
                let read = pipe.take(max as u64 + 1).read_to_end(&mut bytes);
                sender.send(read.map(|_| bytes))
            });
            let bytes = text.recv_timeout(patience)??;
            if bytes.len() > max {
                bail!("too long");
            }
            if kind == PICTURE {
                anyhow::ensure!(is_picture(&bytes), "not a picture");
                return Ok(Copied::Picture(bytes));
            }
            let text = String::from_utf8(bytes)?.replace("\r\n", "\n");
            Ok(Copied::Text(text))
        };
        let text = if (watcher.wanted)() {
            read().ok()
        } else {
            None
        };
        (watcher.changed)(text);
    }
}

macro_rules! data_control {
    ($manager:ty, $device:ty, $device_event:path, $opcode:path, $offer:ty, $offer_event:path) => {
        delegate_noop!(State: ignore $manager);

        impl Dispatch<$device, ()> for State {
            fn event(
                state: &mut Self,
                _: &$device,
                event: <$device as Proxy>::Event,
                _: &(),
                connection: &Connection,
                _: &QueueHandle<Self>,
            ) {
                use $device_event as Event;
                match event {
                    Event::DataOffer { id } => drop(state.offers.insert(id.id(), Vec::new())),
                    Event::Selection { id } => {
                        state.selected(id.as_ref().map(Proxy::id), connection, |kind, pipe| {
                            if let Some(offer) = &id {
                                offer.receive(kind, pipe.as_fd());
                            }
                        });
                        if let Some(offer) = id {
                            offer.destroy();
                        }
                    }
                    Event::PrimarySelection { id: Some(offer) } => {
                        state.offers.remove(&offer.id());
                        offer.destroy();
                    }
                    _ => {}
                }
            }

            event_created_child!(State, $device, [$opcode => ($offer, ())]);
        }

        impl Dispatch<$offer, ()> for State {
            fn event(
                state: &mut Self,
                offer: &$offer,
                event: <$offer as Proxy>::Event,
                _: &(),
                _: &Connection,
                _: &QueueHandle<Self>,
            ) {
                if let $offer_event { mime_type } = event {
                    state.offers.entry(offer.id()).or_default().push(mime_type);
                }
            }
        }
    };
}

data_control!(
    ext::ext_data_control_manager_v1::ExtDataControlManagerV1,
    ext::ext_data_control_device_v1::ExtDataControlDeviceV1,
    ext::ext_data_control_device_v1::Event,
    ext::ext_data_control_device_v1::EVT_DATA_OFFER_OPCODE,
    ext::ext_data_control_offer_v1::ExtDataControlOfferV1,
    ext::ext_data_control_offer_v1::Event::Offer
);
data_control!(
    wlr::zwlr_data_control_manager_v1::ZwlrDataControlManagerV1,
    wlr::zwlr_data_control_device_v1::ZwlrDataControlDeviceV1,
    wlr::zwlr_data_control_device_v1::Event,
    wlr::zwlr_data_control_device_v1::EVT_DATA_OFFER_OPCODE,
    wlr::zwlr_data_control_offer_v1::ZwlrDataControlOfferV1,
    wlr::zwlr_data_control_offer_v1::Event::Offer
);
delegate_noop!(State: ignore WlSeat);

impl Dispatch<WlRegistry, GlobalListContents> for State {
    fn event(
        _: &mut Self,
        _: &WlRegistry,
        _: <WlRegistry as Proxy>::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    #[ignore = "needs a Wayland desktop with data-control"]
    fn secrets_are_not_read() {
        let (sender, told) = mpsc::channel();
        watch(Watcher {
            wanted: Box::new(|| true),
            changed: Box::new(move |text| drop(sender.send(text))),
        })
        .unwrap();
        for secret in [true, false] {
            let mut options = Options::new();
            let text = Source::Bytes(b"password".as_slice().into());
            let copied = options.sensitive(secret).clone().copy(text, MimeType::Text);
            copied.unwrap();
            let text = told.recv_timeout(Duration::from_secs(5)).unwrap();
            assert_eq!(text.is_none(), secret);
            assert_eq!(now().unwrap().is_none(), secret);
        }
    }
}
