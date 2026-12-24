//! HID over GATT through BlueZ, which needs neither root nor a change of its settings.
use super::{lock, report_map, Port, Status, Trouble, REPORTS};
use anyhow::{Context, Result};
use socket2::{Domain, Socket, Type};
use std::collections::HashMap;
use std::io::Read;
use std::net::Shutdown;
use std::os::fd::OwnedFd as Fd;
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tokio::sync::{oneshot, Notify};
use zbus::connection::Builder;
use zbus::fdo::{Error, ObjectManager, ObjectManagerProxy, PropertiesProxy};
use zbus::{interface, Connection, ObjectPath, OwnedFd, OwnedObjectPath, OwnedVariant, Variant};

const BLUEZ: &str = "org.bluez";
const GATT: &str = "org.bluez.GattManager1";
const ADVERTISING: &str = "org.bluez.LEAdvertisingManager1";
const AGENTS: &str = "org.bluez.AgentManager1";
const ROOT: &str = "/net/yumistack/zerolink";
const HID: &str = "/net/yumistack/zerolink/hid";
const BATTERY: &str = "/net/yumistack/zerolink/battery";
const ABOUT: &str = "/net/yumistack/zerolink/about";
const AGENT: &str = "/net/yumistack/zerolink/agent";
const ADVERTISEMENT: &str = "/net/yumistack/zerolink/advertisement";
/// What fits next to the rest of an advertisement.
const MAX_NAME: usize = 18;

type Options = HashMap<String, OwnedVariant>;

pub async fn run(port: Arc<Port>, mut stop: oneshot::Receiver<()>) {
    loop {
        // BlueZ keeps what a paired device asked for when that leaves, and never tells about it
        // again, so each time starts anew.
        let ended = session(&port, &mut stop).await;
        port.disconnect();
        match ended {
            Ok(true) => {}
            Ok(false) => return,
            Err(error) => return port.tell(Status::failed(&error)),
        }
    }
}

/// True when the other device left, false when this one ends it.
async fn session(port: &Arc<Port>, stop: &mut oneshot::Receiver<()>) -> Result<bool> {
    let bus = connect(Builder::system()).await?;
    let guest = Arc::new(Guest {
        port: port.clone(),
        held: Mutex::default(),
        came: Notify::new(),
        left: Notify::new(),
    });
    let ended = tokio::select! {
        _ = stop => Ok(false),
        ended = serve(&bus, &guest) => ended.map(|()| true),
    };
    for socket in lock(&guest.held).sockets.values() {
        let _ = socket.shutdown(Shutdown::Both);
    }
    // BlueZ forgets all of it with the connection.
    let _ = bus.close().await;
    ended
}

/// Serves from the start, or a call of BlueZ that comes early gets no answer.
async fn connect(bus: Builder<'_>) -> Result<Connection> {
    let bus = bus.serve_at(ROOT, ObjectManager).build().await;
    bus.context("no system bus")
}

/// Until the other device leaves.
async fn serve(bus: &Connection, guest: &Arc<Guest>) -> Result<()> {
    let (adapter, name) = adapter(bus).await?;
    let adapter = adapter.as_str();
    guest.port.tell(Status::Waiting(name.clone()));
    export(bus, guest, &name).await?;
    let path = ObjectPath::from_static_str_unchecked;
    let none = HashMap::<&str, Variant>::new;
    // Without an agent of its own, anybody near could pair where the desktop has none.
    let body = (path(AGENT), "DisplayYesNo");
    call(bus, "/org/bluez", AGENTS, "RegisterAgent", &body).await?;
    let body = (path(AGENT),);
    call(bus, "/org/bluez", AGENTS, "RequestDefaultAgent", &body).await?;
    let body = (path(ROOT), none());
    call(bus, adapter, GATT, "RegisterApplication", &body).await?;
    let body = (path(ADVERTISEMENT), none());
    call(bus, adapter, ADVERTISING, "RegisterAdvertisement", &body).await?;
    guest.came.notified().await;
    let body = (path(ADVERTISEMENT),);
    // Some adapters stop by themselves.
    let _ = call(bus, adapter, ADVERTISING, "UnregisterAdvertisement", &body).await;
    guest.left.notified().await;
    Ok(())
}

async fn call<B: serde::Serialize + zbus::DynamicType>(
    bus: &Connection,
    path: &str,
    interface: &str,
    member: &'static str,
    body: &B,
) -> Result<()> {
    bus.call_method(Some(BLUEZ), path, Some(interface), member, body)
        .await
        .context(member)?;
    Ok(())
}

/// The first one that can do this, and the name that others see it under.
async fn adapter(bus: &Connection) -> Result<(OwnedObjectPath, String)> {
    let all = ObjectManagerProxy::builder(bus)
        .destination(BLUEZ)
        .path("/")
        .build()
        .await?
        .get_managed_objects()
        .await
        .context("no bluetoothd")
        .context(Trouble::Unsupported)?;
    let mut adapters: Vec<_> = all
        .into_iter()
        .filter(|(_, has)| has.contains_key(GATT) && has.contains_key(ADVERTISING))
        .collect();
    adapters.sort_by(|a, b| a.0.cmp(&b.0));
    let (path, interfaces) = adapters
        .into_iter()
        .next()
        .context("no adapter")
        .context(Trouble::Unsupported)?;
    let about = interfaces.get("org.bluez.Adapter1").context("no adapter")?;
    let powered = about.get("Powered").and_then(|v| bool::try_from(v).ok());
    anyhow::ensure!(powered == Some(true), Trouble::Off);
    let name = about.get("Alias").and_then(|v| <&str>::try_from(v).ok());
    Ok((path, name.unwrap_or("Zero Link").into()))
}

async fn export(bus: &Connection, guest: &Arc<Guest>, name: &str) -> zbus::Result<()> {
    let server = bus.object_server();
    let known = |service, uuid: &str, flags, value: &[u8]| Known {
        uuid: uuid.into(),
        service,
        flags,
        value: value.into(),
    };
    for (path, uuid) in [(HID, "1812"), (BATTERY, "180f"), (ABOUT, "180a")] {
        server.at(path, Service(uuid)).await?;
    }
    // HID 1.11, can be connected to at any time.
    let info = known(HID, "2a4a", &["read"], &[0x11, 0x01, 0x00, 0x02]);
    server.at(format!("{HID}/info"), info).await?;
    // Encrypted, which makes iOS pair.
    let map = known(HID, "2a4b", &["encrypt-read"], &report_map());
    server.at(format!("{HID}/map"), map).await?;
    let control = known(HID, "2a4c", &["write-without-response"], &[]);
    server.at(format!("{HID}/control"), control).await?;
    for (id, size) in REPORTS {
        let path = format!("{HID}/report{id}");
        let reference = Reference {
            of: path.clone(),
            id,
        };
        let guest = guest.clone();
        server.at(path.as_str(), Report { id, size, guest }).await?;
        server.at(format!("{path}/reference"), reference).await?;
    }
    let level = known(BATTERY, "2a19", &["read"], &[100]);
    server.at(format!("{BATTERY}/level"), level).await?;
    // From the USB list: Linux Foundation.
    let maker = [0x02, 0x6b, 0x1d, 0x46, 0x02, 0x01, 0x00];
    let maker = known(ABOUT, "2a50", &["read"], &maker);
    server.at(format!("{ABOUT}/maker"), maker).await?;
    // The other device believes what it remembers of services that look the same, and would not ask
    // for reports again.
    let now = SystemTime::now().duration_since(UNIX_EPOCH);
    let new = now.unwrap_or_default().as_nanos() & 0xffff_ffff_ffff;
    let new = known(
        ABOUT,
        &format!("5a4c0000-0000-4000-8000-{new:012x}"),
        &["read"],
        &[],
    );
    server.at(format!("{ABOUT}/new"), new).await?;
    let agent = Agent {
        guest: guest.clone(),
        name: name.into(),
    };
    server.at(AGENT, agent).await?;
    let cut = name
        .char_indices()
        .map(|(at, letter)| at + letter.len_utf8());
    let cut = cut.take_while(|end| *end <= MAX_NAME).last().unwrap_or(0);
    server
        .at(ADVERTISEMENT, Advertisement(name[..cut].into()))
        .await?;
    Ok(())
}

/// The device that this one is a mouse and keyboard for. Others are refused meanwhile.
struct Guest {
    port: Arc<Port>,
    held: Mutex<Held>,
    came: Notify,
    left: Notify,
}

#[derive(Default)]
struct Held {
    device: Option<OwnedObjectPath>,
    /// By report. BlueZ sends on what is written there, to this device only.
    sockets: HashMap<u8, Socket>,
}

impl Guest {
    /// Its end of a new socket for the reports with this number, and whether it is the first.
    fn admit(self: &Arc<Self>, device: OwnedObjectPath, id: u8) -> Result<(Fd, bool)> {
        let mut held = lock(&self.held);
        let first = held.device.is_none();
        anyhow::ensure!(
            first || held.device.as_ref() == Some(&device),
            "another device is connected"
        );
        let (ours, theirs) = Socket::pair(Domain::UNIX, Type::SEQPACKET, None)?;
        theirs.set_nonblocking(true)?;
        ours.set_write_timeout(Some(Duration::from_secs(1)))?;
        let mut watched = ours.try_clone()?;
        let guest = self.clone();
        std::thread::Builder::new()
            .name("hid guest".into())
            .spawn(move || {
                // Nothing ever comes but the end.
                while watched.read(&mut [0; 8]).is_ok_and(|size| size > 0) {}
                guest.left.notify_one();
            })?;
        held.device = Some(device);
        held.sockets.insert(id, ours);
        Ok((theirs.into(), first))
    }

    fn welcome(self: &Arc<Self>, name: String) {
        let guest = self.clone();
        let write = move |id: u8, data: &[u8]| {
            // Asked for one after the other, so some may not be there yet. When it left, the other
            // end tells.
            if let Some(socket) = lock(&guest.held).sockets.get(&id) {
                let _ = socket.send(data);
            }
        };
        self.port.connect(name, Box::new(write));
        self.came.notify_one();
    }
}

struct Service(&'static str);

#[interface(name = "org.bluez.GattService1")]
impl Service {
    #[zbus(property, name = "UUID")]
    fn uuid(&self) -> &str {
        self.0
    }

    #[zbus(property)]
    fn primary(&self) -> bool {
        true
    }
}

fn from_offset(value: &[u8], options: &Options) -> Vec<u8> {
    let offset = options.get("offset").and_then(|v| u16::try_from(v).ok());
    let rest = value.get(offset.unwrap_or(0).into()..);
    rest.unwrap_or_default().into()
}

/// A characteristic that stays the same.
struct Known {
    uuid: String,
    service: &'static str,
    flags: &'static [&'static str],
    value: Vec<u8>,
}

#[interface(name = "org.bluez.GattCharacteristic1")]
impl Known {
    #[zbus(property, name = "UUID")]
    fn uuid(&self) -> &str {
        &self.uuid
    }

    #[zbus(property)]
    fn service(&self) -> ObjectPath<'_> {
        ObjectPath::from_static_str_unchecked(self.service)
    }

    #[zbus(property)]
    fn flags(&self) -> Vec<&str> {
        self.flags.to_vec()
    }

    fn read_value(&self, options: Options) -> Vec<u8> {
        from_offset(&self.value, &options)
    }

    /// The other device tells that it sleeps or wakes, which changes nothing.
    fn write_value(&self, _value: Vec<u8>, _options: Options) {}
}

struct Report {
    id: u8,
    size: usize,
    guest: Arc<Guest>,
}

#[interface(name = "org.bluez.GattCharacteristic1")]
impl Report {
    #[zbus(property, name = "UUID")]
    fn uuid(&self) -> &str {
        "2a4d"
    }

    #[zbus(property)]
    fn service(&self) -> ObjectPath<'_> {
        ObjectPath::from_static_str_unchecked(HID)
    }

    #[zbus(property)]
    fn flags(&self) -> Vec<&str> {
        vec!["encrypt-read", "notify"]
    }

    /// With this BlueZ asks for a socket for each device, and does not send to all of them.
    #[zbus(property)]
    fn notify_acquired(&self) -> bool {
        false
    }

    fn read_value(&self, options: Options) -> Vec<u8> {
        from_offset(&vec![0; self.size], &options)
    }

    async fn acquire_notify(
        &self,
        options: Options,
        #[zbus(connection)] bus: &Connection,
    ) -> Result<(OwnedFd, u16), Error> {
        let device = options.get("device").and_then(|v| v.try_clone().ok());
        let device = device.and_then(|v| OwnedObjectPath::try_from(v).ok());
        let device = device.ok_or_else(|| Error::InvalidArgs("no device".into()))?;
        let mtu = options.get("mtu").and_then(|v| u16::try_from(v).ok());
        let (socket, first) = self
            .guest
            .admit(device.clone(), self.id)
            .map_err(|e| Error::AccessDenied(e.to_string()))?;
        if first {
            let name = name_of(bus, &device).await;
            self.guest.welcome(name.unwrap_or_default());
        }
        Ok((std::os::fd::OwnedFd::from(socket).into(), mtu.unwrap_or(23)))
    }
}

async fn name_of(bus: &Connection, device: &OwnedObjectPath) -> Result<String> {
    let about = PropertiesProxy::builder(bus)
        .destination(BLUEZ)
        .path(device)
        .build()
        .await?;
    let interface = zbus::names::InterfaceName::try_from("org.bluez.Device1")?;
    Ok(about.get(interface, "Alias").await?.try_into()?)
}

/// Tells which report a characteristic is.
struct Reference {
    of: String,
    id: u8,
}

#[interface(name = "org.bluez.GattDescriptor1")]
impl Reference {
    #[zbus(property, name = "UUID")]
    fn uuid(&self) -> &str {
        "2908"
    }

    #[zbus(property)]
    fn characteristic(&self) -> ObjectPath<'_> {
        ObjectPath::from_str_unchecked(&self.of)
    }

    #[zbus(property)]
    fn flags(&self) -> Vec<&str> {
        vec!["encrypt-read"]
    }

    fn read_value(&self, options: Options) -> Vec<u8> {
        // An input report.
        from_offset(&[self.id, 1], &options)
    }
}

struct Advertisement(String);

#[interface(name = "org.bluez.LEAdvertisement1")]
impl Advertisement {
    #[zbus(property, name = "Type")]
    fn kind(&self) -> &str {
        "peripheral"
    }

    #[zbus(property, name = "ServiceUUIDs")]
    fn services(&self) -> Vec<&str> {
        vec!["1812"]
    }

    #[zbus(property)]
    fn local_name(&self) -> &str {
        &self.0
    }

    /// A keyboard.
    #[zbus(property)]
    fn appearance(&self) -> u16 {
        0x03c1
    }

    #[zbus(property)]
    fn discoverable(&self) -> bool {
        true
    }

    fn release(&self) {}
}

/// Asks the owner before a device may pair.
struct Agent {
    guest: Arc<Guest>,
    /// Of this device.
    name: String,
}

impl Agent {
    async fn ask(&self, code: Option<String>) -> Result<(), Error> {
        let port = &self.guest.port;
        if lock(&self.guest.held).device.is_some() {
            return Err(Error::AccessDenied("another device is connected".into()));
        }
        let yes = port.ask(code).await;
        port.tell(Status::Waiting(self.name.clone()));
        yes.then_some(())
            .ok_or_else(|| Error::AccessDenied("refused".into()))
    }
}

#[interface(name = "org.bluez.Agent1")]
impl Agent {
    async fn request_confirmation(&self, _device: OwnedObjectPath, code: u32) -> Result<(), Error> {
        self.ask(Some(format!("{code:06}"))).await
    }

    async fn request_authorization(&self, _device: OwnedObjectPath) -> Result<(), Error> {
        self.ask(None).await
    }

    /// Those of classic Bluetooth, such as sound. With one of them an iPad would not come back to
    /// what is needed here.
    fn authorize_service(&self, _device: OwnedObjectPath, _uuid: String) -> Result<(), Error> {
        Err(Error::AccessDenied("not while this is a keyboard".into()))
    }

    fn cancel(&self) {
        *lock(&self.guest.port.asked) = None;
    }

    fn release(&self) {}
}

#[cfg(test)]
mod tests;
