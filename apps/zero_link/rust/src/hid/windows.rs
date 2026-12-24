//! HID over GATT. Windows asks its owner itself before another device may pair.
use super::{report_map, Port, Status, Trouble, REPORTS};
use anyhow::{Context, Result};
use std::collections::HashMap;
use std::sync::Arc;
use tokio::sync::{oneshot, Notify};
use windows::core::GUID;
use windows::Devices::Bluetooth::GenericAttributeProfile::{
    GattCharacteristicProperties, GattCommunicationStatus, GattLocalCharacteristic,
    GattLocalCharacteristicParameters, GattLocalDescriptorParameters, GattLocalService,
    GattProtectionLevel, GattServiceProvider, GattServiceProviderAdvertisingParameters,
    GattSubscribedClient,
};
use windows::Devices::Bluetooth::{BluetoothAdapter, BluetoothError, BluetoothLEDevice};
use windows::Foundation::TypedEventHandler;
use windows::Storage::Streams::{DataWriter, IBuffer};

const PLAIN: GattProtectionLevel = GattProtectionLevel::Plain;
/// Makes iOS pair.
const SECURE: GattProtectionLevel = GattProtectionLevel::EncryptionRequired;

pub async fn run(port: Arc<Port>, stop: oneshot::Receiver<()>) {
    let ended = tokio::select! {
        _ = stop => Ok(()),
        ended = serve(&port) => ended,
    };
    port.disconnect();
    if let Err(error) = ended {
        port.tell(Status::failed(&error));
    }
}

/// Stops what it offers when dropped.
struct Offer(Vec<GattServiceProvider>);

impl Offer {
    async fn add(&mut self, short: u16) -> Result<GattLocalService> {
        let made = GattServiceProvider::CreateAsync(uuid(short))?.await?;
        if made.Error()? == BluetoothError::RadioNotAvailable {
            anyhow::bail!(Trouble::Off);
        }
        let service = made.ServiceProvider().context(Trouble::Unsupported)?;
        self.0.push(service.clone());
        Ok(service.Service()?)
    }

    /// Found by new devices, or only by those that know this one.
    fn advertise(&self, to_all: bool) -> windows::core::Result<()> {
        let parameters = GattServiceProviderAdvertisingParameters::new()?;
        parameters.SetIsConnectable(true)?;
        parameters.SetIsDiscoverable(to_all)?;
        for service in &self.0 {
            // What runs already keeps how it was started. The first time nothing runs.
            let _ = service.StopAdvertising();
            service.StartAdvertisingWithParameters(&parameters)?;
        }
        Ok(())
    }
}

impl Drop for Offer {
    fn drop(&mut self) {
        for service in &self.0 {
            let _ = service.StopAdvertising();
        }
    }
}

async fn serve(port: &Port) -> Result<()> {
    // Null without one, which is an error here.
    let adapter = BluetoothAdapter::GetDefaultAsync()?.await;
    let adapter = adapter.context(Trouble::Unsupported)?;
    anyhow::ensure!(adapter.IsPeripheralRoleSupported()?, Trouble::Unsupported);
    let mut offer = Offer(Vec::new());
    let hid = offer.add(0x1812).await?;
    let read = GattCharacteristicProperties::Read;
    // HID 1.11, can be connected to at any time.
    let info = [0x11, 0x01, 0x00, 0x02];
    characteristic(&hid, 0x2a4a, read, Some(&info), PLAIN).await?;
    characteristic(&hid, 0x2a4b, read, Some(&report_map()), SECURE).await?;
    let control = GattCharacteristicProperties::WriteWithoutResponse;
    characteristic(&hid, 0x2a4c, control, None, PLAIN).await?;
    let changed = Arc::new(Notify::new());
    let mut reports = HashMap::new();
    for (id, size) in REPORTS {
        let kind = read | GattCharacteristicProperties::Notify;
        let report = characteristic(&hid, 0x2a4d, kind, Some(&vec![0; size]), SECURE).await?;
        let reference = GattLocalDescriptorParameters::new()?;
        // An input report.
        reference.SetStaticValue(&buffer(&[id, 1])?)?;
        reference.SetReadProtectionLevel(SECURE)?;
        let made = report.CreateDescriptorAsync(uuid(0x2908), &reference)?;
        made.await?.Descriptor()?;
        let changed = changed.clone();
        report.SubscribedClientsChanged(&TypedEventHandler::new(move |_, _| {
            changed.notify_one();
            Ok(())
        }))?;
        reports.insert(id, report);
    }
    let battery = offer.add(0x180f).await?;
    characteristic(&battery, 0x2a19, read, Some(&[100]), PLAIN).await?;

    let own = std::env::var("COMPUTERNAME").unwrap_or_default();
    loop {
        offer.advertise(true)?;
        port.tell(Status::Waiting(own.clone()));
        // One device at a time, the first that takes all reports.
        let guest = loop {
            if let Some(guest) = common(&reports) {
                break guest;
            }
            changed.notified().await;
        };
        let _ = offer.advertise(false);
        let name = name(&guest).await.unwrap_or_default();
        let (to, all) = (guest.clone(), reports.clone());
        let write = move |id: u8, data: &[u8]| {
            // Tried again after a busy moment, or a key would stay down.
            let report = all.get(&id);
            let _ = report.is_some_and(|r| (0..3).any(|_| send(r, &to, data).is_ok()));
        };
        port.connect(name, Box::new(write));
        while clients(&reports).any(|there| there == guest) {
            changed.notified().await;
        }
        port.disconnect();
    }
}

fn clients(
    reports: &HashMap<u8, GattLocalCharacteristic>,
) -> impl Iterator<Item = String> + use<'_> {
    let clients = reports
        .get(&super::KEYS)
        .and_then(|r| r.SubscribedClients().ok());
    clients
        .into_iter()
        .flatten()
        .filter_map(|client| device(&client).ok())
}

fn common(reports: &HashMap<u8, GattLocalCharacteristic>) -> Option<String> {
    clients(reports).find(|id| reports.values().all(|r| find(r, id).is_some()))
}

fn device(client: &GattSubscribedClient) -> windows::core::Result<String> {
    Ok(client.Session()?.DeviceId()?.Id()?.to_string_lossy())
}

fn find(report: &GattLocalCharacteristic, id: &str) -> Option<GattSubscribedClient> {
    let clients = report.SubscribedClients().ok()?;
    clients
        .into_iter()
        .find(|c| device(c).is_ok_and(|c| c == id))
}

/// Waits until it is gone, as Windows may turn two around.
fn send(report: &GattLocalCharacteristic, to: &str, data: &[u8]) -> Result<()> {
    let client = find(report, to).context("it left")?;
    let sent = report
        .NotifyValueForSubscribedClientAsync(&buffer(data)?, &client)?
        .join()?;
    anyhow::ensure!(sent.Status()? == GattCommunicationStatus::Success);
    Ok(())
}

async fn name(device: &str) -> Result<String> {
    let device = BluetoothLEDevice::FromIdAsync(&device.into())?.await?;
    Ok(device.Name()?.to_string_lossy())
}

fn uuid(short: u16) -> GUID {
    GUID::from_u128(0x1000_8000_0080_5f9b_34fb | u128::from(short) << 96)
}

fn buffer(data: &[u8]) -> windows::core::Result<IBuffer> {
    let writer = DataWriter::new()?;
    writer.WriteBytes(data)?;
    writer.DetachBuffer()
}

async fn characteristic(
    service: &GattLocalService,
    short: u16,
    kind: GattCharacteristicProperties,
    value: Option<&[u8]>,
    protection: GattProtectionLevel,
) -> Result<GattLocalCharacteristic> {
    let parameters = GattLocalCharacteristicParameters::new()?;
    parameters.SetCharacteristicProperties(kind)?;
    parameters.SetReadProtectionLevel(protection)?;
    if let Some(value) = value {
        parameters.SetStaticValue(&buffer(value)?)?;
    }
    let made = service.CreateCharacteristicAsync(uuid(short), &parameters)?;
    Ok(made.await?.Characteristic()?)
}
