//! BlueZ is played by the test, at the other end of a private bus.
use super::*;
use crate::hid::{Write, KEYS, TOUCH};
use tokio::sync::mpsc;
use tokio::time::timeout;

const SOON: Duration = Duration::from_secs(5);

/// The object of an adapter.
struct Adapter(mpsc::UnboundedSender<&'static str>);

#[interface(name = "org.bluez.GattManager1")]
impl Adapter {
    fn register_application(&self, app: ObjectPath<'_>, _options: Options) {
        assert_eq!(app.as_str(), ROOT);
        self.0.send("app").unwrap();
    }
}

struct Advertising(mpsc::UnboundedSender<&'static str>);

#[interface(name = "org.bluez.LEAdvertisingManager1")]
impl Advertising {
    fn register_advertisement(&self, _advertisement: ObjectPath<'_>, _options: Options) {
        self.0.send("seen").unwrap();
    }

    fn unregister_advertisement(&self, _advertisement: ObjectPath<'_>) {
        self.0.send("unseen").unwrap();
    }
}

struct Agents(mpsc::UnboundedSender<&'static str>);

#[interface(name = "org.bluez.AgentManager1")]
impl Agents {
    fn register_agent(&self, _agent: ObjectPath<'_>, can: &str) {
        assert_eq!(can, "DisplayYesNo");
        self.0.send("agent").unwrap();
    }

    fn request_default_agent(&self, _agent: ObjectPath<'_>) {}
}

struct About(bool);

#[interface(name = "org.bluez.Adapter1")]
impl About {
    #[zbus(property)]
    fn powered(&self) -> bool {
        self.0
    }

    #[zbus(property)]
    fn alias(&self) -> &str {
        "คอมของฉันในห้องทำงาน"
    }
}

struct Phone;

#[interface(name = "org.bluez.Device1")]
impl Phone {
    #[zbus(property)]
    fn alias(&self) -> &str {
        "iPhone"
    }
}

struct Bluez {
    bus: Connection,
    done: mpsc::UnboundedReceiver<&'static str>,
}

impl Bluez {
    /// It, and the other end of its bus.
    async fn new(powered: bool) -> (Self, Connection) {
        let (here, there) = std::os::unix::net::UnixStream::pair().unwrap();
        let (told, done) = mpsc::unbounded_channel();
        let server = Builder::unix_stream(here)
            .server("00112233445566778899aabbccddeeff")
            .p2p()
            .serve_at("/", ObjectManager)
            .serve_at("/org/bluez", Agents(told.clone()))
            .serve_at("/org/bluez/hci0", Adapter(told.clone()))
            .serve_at("/org/bluez/hci0", Advertising(told))
            .serve_at("/org/bluez/hci0", About(powered))
            .serve_at("/phone", Phone);
        let client = connect(Builder::unix_stream(there).p2p());
        let (bus, client) = tokio::join!(server.build(), client);
        (
            Self {
                bus: bus.unwrap(),
                done,
            },
            client.unwrap(),
        )
    }

    async fn call<B, R>(&self, path: &str, interface: &str, member: &str, body: &B) -> Result<R>
    where
        B: serde::Serialize + zbus::DynamicType,
        R: for<'d> zbus::zvariant::DynamicDeserialize<'d>,
    {
        let calling = self
            .bus
            .call_method(None::<&str>, path, Some(interface), member, body);
        Ok(timeout(SOON, calling).await??.body().deserialize()?)
    }

    async fn subscribe(&self, id: u8, device: &'static str) -> Result<OwnedFd> {
        let options = HashMap::from([
            ("device", Variant::from(ObjectPath::try_from(device)?)),
            ("mtu", Variant::from(185u16)),
        ]);
        let path = format!("{HID}/report{id}");
        let interface = "org.bluez.GattCharacteristic1";
        let (socket, mtu): (OwnedFd, u16) = self
            .call(&path, interface, "AcquireNotify", &(options,))
            .await?;
        assert_eq!(mtu, 185);
        Ok(socket)
    }
}

fn port() -> (Arc<Port>, mpsc::UnboundedReceiver<Status>) {
    let (told, heard) = mpsc::unbounded_channel();
    let port = Port {
        tell: Box::new(move |status| drop(told.send(status))),
        write: Mutex::<Option<Write>>::default(),
        asked: Mutex::default(),
    };
    (Arc::new(port), heard)
}

fn guest(port: &Arc<Port>) -> Arc<Guest> {
    Arc::new(Guest {
        port: port.clone(),
        held: Mutex::default(),
        came: Notify::new(),
        left: Notify::new(),
    })
}

#[tokio::test(flavor = "multi_thread")]
async fn an_iphone_pairs_connects_and_leaves() -> Result<()> {
    let (mut bluez, bus) = Bluez::new(true).await;
    let (port, mut heard) = port();
    let guest = guest(&port);
    let serving = {
        let (bus, guest) = (bus.clone(), guest.clone());
        tokio::spawn(async move { serve(&bus, &guest).await })
    };
    for step in ["agent", "app", "seen"] {
        assert_eq!(timeout(SOON, bluez.done.recv()).await?, Some(step));
    }
    assert!(matches!(heard.recv().await, Some(Status::Waiting(_))));

    // What BlueZ reads out of it.
    let manager = "org.freedesktop.DBus.ObjectManager";
    let objects: zbus::fdo::ManagedObjects =
        bluez.call(ROOT, manager, "GetManagedObjects", &()).await?;
    let map = &objects[&OwnedObjectPath::try_from(format!("{HID}/map"))?];
    let flags = map["org.bluez.GattCharacteristic1"]["Flags"].try_clone()?;
    assert_eq!(Vec::<String>::try_from(flags)?, ["encrypt-read"]);
    let options = HashMap::from([("offset", Variant::from(180u16))]);
    let (path, interface) = (format!("{HID}/map"), "org.bluez.GattCharacteristic1");
    let rest: Vec<u8> = bluez
        .call(&path, interface, "ReadValue", &(options,))
        .await?;
    assert_eq!(rest, report_map()[180..]);

    // The owner says no, then yes.
    let phone = ObjectPath::try_from("/phone")?;
    for yes in [false, true] {
        let body = (&phone, 1234u32);
        let agent = "org.bluez.Agent1";
        let pairing = bluez.call::<_, ()>(AGENT, agent, "RequestConfirmation", &body);
        let answering = async {
            assert_eq!(
                heard.recv().await,
                Some(Status::Asks(Some("001234".into())))
            );
            let asked = lock(&port.asked).take().unwrap();
            asked.send(yes).unwrap();
        };
        assert_eq!(tokio::join!(pairing, answering).0.is_ok(), yes);
        if !yes {
            assert!(matches!(heard.recv().await, Some(Status::Waiting(_))));
        }
    }

    let keys = bluez.subscribe(KEYS, "/phone").await?;
    assert_eq!(heard.recv().await, Some(Status::Connected("iPhone".into())));
    let touch = bluez.subscribe(TOUCH, "/phone").await?;
    assert_eq!(timeout(SOON, bluez.done.recv()).await?, Some("unseen"));
    assert!(bluez.subscribe(KEYS, "/other").await.is_err());
    let write = |id, data: &[u8]| lock(&port.write).as_mut().unwrap()(id, data);
    write(KEYS, &[1, 2]);
    write(TOUCH, &[3]);
    // Each report is one packet, on the socket of its own.
    let mut read = [0; 8];
    let keys: Socket = std::os::fd::OwnedFd::from(keys).into();
    keys.set_nonblocking(false)?;
    assert_eq!((&keys).read(&mut read)?, 2);
    assert_eq!(read[..2], [1, 2]);

    drop((keys, touch));
    timeout(SOON, serving).await???;
    Ok(())
}

#[tokio::test(flavor = "multi_thread")]
async fn says_that_bluetooth_is_off() {
    let (_bluez, bus) = Bluez::new(false).await;
    let (port, _heard) = port();
    let error = serve(&bus, &guest(&port)).await.unwrap_err();
    let failed = Status::Failed(Trouble::Off, "Bluetooth is off".into());
    assert_eq!(Status::failed(&error), failed);
}
