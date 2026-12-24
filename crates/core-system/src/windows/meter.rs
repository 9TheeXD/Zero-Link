//! How busy this computer is, from the performance counters that every user may read.
use crate::rate;
use core_proto::{Part, SystemState, Temperature};
use std::collections::HashMap;
use std::ffi::c_void;
use std::ptr::null_mut;
use std::time::Instant;
use windows::Wdk::Graphics::Direct3D::*;
use windows::Win32::NetworkManagement::IpHelper::{
    FreeMibTable, GetIfTable2, IF_TYPE_ETHERNET_CSMACD, IF_TYPE_IEEE80211, MIB_IF_ROW2,
};
use windows::Win32::NetworkManagement::Ndis::NdisPhysicalMediumBluetooth;
use windows::Win32::System::Performance::*;
use windows::Win32::System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX};
use windows::core::{PCWSTR, w};

/// Loads and rates are what happened between two reads.
pub struct Meter {
    query: PDH_HQUERY,
    cpu: PDH_HCOUNTER,
    gpu: PDH_HCOUNTER,
    read: PDH_HCOUNTER,
    write: PDH_HCOUNTER,
    zones: PDH_HCOUNTER,
    /// Bytes down and up, and when.
    net: (Option<(u64, u64)>, Instant),
}

// SAFETY: a query is not bound to a thread, and only one uses it at a time.
unsafe impl Send for Meter {}

impl Meter {
    pub async fn new() -> Self {
        let mut query = PDH_HQUERY::default();
        // SAFETY: a counter that cannot be opened stays null, and then gives no values.
        unsafe {
            PdhOpenQueryW(None, 0, &mut query);
            let add = |path: PCWSTR| {
                let mut counter = PDH_HCOUNTER::default();
                PdhAddEnglishCounterW(query, path, 0, &mut counter);
                counter
            };
            // What the task manager shows. Not every machine has it.
            let mut cpu = add(w!(r"\Processor Information(_Total)\% Processor Utility"));
            if cpu.is_invalid() {
                cpu = add(w!(r"\Processor(_Total)\% Processor Time"));
            }
            let meter = Self {
                query,
                cpu,
                gpu: add(w!(r"\GPU Engine(*)\Utilization Percentage")),
                read: add(w!(r"\PhysicalDisk(_Total)\Disk Read Bytes/sec")),
                write: add(w!(r"\PhysicalDisk(_Total)\Disk Write Bytes/sec")),
                zones: add(w!(r"\Thermal Zone Information(*)\Temperature")),
                net: (transferred(), Instant::now()),
            };
            PdhCollectQueryData(query);
            meter
        }
    }

    /// Blocks a little.
    pub fn read(&mut self) -> SystemState {
        // SAFETY: the query is open.
        unsafe { PdhCollectQueryData(self.query) };
        let net = (transferred(), Instant::now());
        let last = std::mem::replace(&mut self.net, net);
        let seconds = (net.1 - last.1).as_secs_f64();
        let net = last.0.zip(net.0);
        let (total, available) = memory();
        let bytes = |counter| values(counter).first().map(|(_, bytes)| *bytes as u64);
        let mut temperatures = vec![];
        let mut warm = |part: Part, celsius: Option<f64>| {
            // Many boards have a zone that measures nothing.
            if let Some(celsius) = celsius.filter(|c| (1.0..150.0).contains(c)) {
                temperatures.push(Temperature {
                    part: part.into(),
                    celsius: celsius as i32,
                });
            }
        };
        warm(Part::Gpu, gpu_temperature());
        let zones = values(self.zones).into_iter();
        warm(Part::Other, zones.map(|z| z.1 - 273.0).reduce(f64::max));
        SystemState {
            // PDH ends it at 100. It is more while the processor runs faster than it is sold for.
            cpu: values(self.cpu).first().map(|(_, load)| *load as u32),
            gpu: busiest_engine(values(self.gpu)),
            memory_used: total - available,
            memory_total: total,
            net_down: net.and_then(|(last, now)| rate(last.0, now.0, seconds)),
            net_up: net.and_then(|(last, now)| rate(last.1, now.1, seconds)),
            disk_read: bytes(self.read),
            disk_write: bytes(self.write),
            temperatures,
            can: super::can().into_iter().map(Into::into).collect(),
        }
    }
}

impl Drop for Meter {
    fn drop(&mut self) {
        // SAFETY: nothing uses its counters any more.
        unsafe { PdhCloseQuery(self.query) };
    }
}

/// Of every instance of a counter, with its name.
fn values(counter: PDH_HCOUNTER) -> Vec<(String, f64)> {
    let format = PDH_FMT_DOUBLE;
    let (mut bytes, mut count) = (0, 0);
    // SAFETY: the buffer is as large as it says, and the names point into it.
    unsafe {
        PdhGetFormattedCounterArrayW(counter, format, &mut bytes, &mut count, None);
        let item = size_of::<PDH_FMT_COUNTERVALUE_ITEM_W>();
        let mut items =
            vec![PDH_FMT_COUNTERVALUE_ITEM_W::default(); (bytes as usize).div_ceil(item)];
        let buffer = Some(items.as_mut_ptr());
        if bytes == 0
            || PdhGetFormattedCounterArrayW(counter, format, &mut bytes, &mut count, buffer) != 0
        {
            return vec![];
        }
        let items = items[..count as usize].iter();
        items
            .filter(|item| item.FmtValue.CStatus <= PDH_CSTATUS_NEW_DATA)
            .map(|item| {
                let name = item.szName.to_string().unwrap_or_default();
                (name, item.FmtValue.Anonymous.doubleValue)
            })
            .collect()
    }
}

/// Each program counts by itself on every engine of every card, such as
/// `pid_1234_luid_0x0_0xD3A4_phys_0_eng_0_engtype_3D`. The task manager shows the busiest, too.
fn busiest_engine(loads: Vec<(String, f64)>) -> Option<u32> {
    let mut engines = HashMap::<String, f64>::new();
    for (name, load) in loads {
        let engine = name.split_once("_luid_").map_or(name.as_str(), |n| n.1);
        *engines.entry(engine.into()).or_default() += load;
    }
    let busiest = engines.into_values().reduce(f64::max)?;
    Some(busiest.min(100.0) as u32)
}

/// Of the warmest card. Drivers since 2018 tell it.
fn gpu_temperature() -> Option<f64> {
    let mut adapters = [D3DKMT_ADAPTERINFO::default(); 16];
    let mut list = D3DKMT_ENUMADAPTERS2 {
        NumAdapters: adapters.len() as u32,
        pAdapters: adapters.as_mut_ptr(),
    };
    let mut warmest = None;
    // SAFETY: both structures say how large what they point to is.
    unsafe {
        if D3DKMTEnumAdapters2(&mut list).is_err() {
            return None;
        }
        for adapter in &adapters[..list.NumAdapters as usize] {
            let mut data = D3DKMT_ADAPTER_PERFDATA::default();
            let mut ask = D3DKMT_QUERYADAPTERINFO {
                hAdapter: adapter.hAdapter,
                Type: KMTQAITYPE_ADAPTERPERFDATA,
                pPrivateDriverData: (&raw mut data).cast(),
                PrivateDriverDataSize: size_of_val(&data) as u32,
            };
            if D3DKMTQueryAdapterInfo(&mut ask).is_ok() {
                warmest = warmest.max(Some(data.Temperature));
            }
            let _ = D3DKMTCloseAdapter(&D3DKMT_CLOSEADAPTER {
                hAdapter: adapter.hAdapter,
            });
        }
    }
    warmest.map(|tenths| f64::from(tenths) / 10.0)
}

/// All of it, and what programs can still have.
fn memory() -> (u64, u64) {
    let mut status = MEMORYSTATUSEX {
        dwLength: size_of::<MEMORYSTATUSEX>() as u32,
        ..Default::default()
    };
    // SAFETY: only writes to it.
    let _ = unsafe { GlobalMemoryStatusEx(&mut status) };
    (status.ullTotalPhys, status.ullAvailPhys)
}

/// The real network cards.
fn hardware() -> Vec<MIB_IF_ROW2> {
    let mut table = null_mut();
    // SAFETY: the table says how many rows follow, and is freed after they are copied.
    unsafe {
        if GetIfTable2(&mut table).is_err() {
            return vec![];
        }
        let rows = (&raw const (*table).Table).cast::<MIB_IF_ROW2>();
        let rows = std::slice::from_raw_parts(rows, (*table).NumEntries as usize);
        let real = |row: &&MIB_IF_ROW2| {
            // The first bit is for hardware. Filters on top of it count the same again.
            row.InterfaceAndOperStatusFlags._bitfield & 1 != 0
                && [IF_TYPE_ETHERNET_CSMACD, IF_TYPE_IEEE80211].contains(&row.Type)
                && row.PhysicalMediumType != NdisPhysicalMediumBluetooth
        };
        let rows = rows.iter().filter(real).copied().collect();
        FreeMibTable(table.cast::<c_void>());
        rows
    }
}

fn transferred() -> Option<(u64, u64)> {
    let cards = hardware().into_iter();
    let cards = cards.map(|card| (card.InOctets, card.OutOctets));
    cards.reduce(|sum, one| (sum.0 + one.0, sum.1 + one.1))
}

/// MAC addresses of the real network cards.
pub fn cards() -> Vec<[u8; 6]> {
    let cards = hardware().into_iter().filter_map(|card| {
        let mac = card.PhysicalAddress.first_chunk::<6>()?;
        (card.PhysicalAddressLength == 6).then_some(*mac)
    });
    cards.collect()
}

#[test]
fn programs_share_an_engine() {
    let load = |name: &str, load| (name.to_string(), load);
    let loads = vec![
        load("pid_1_luid_0x0_0x1_phys_0_eng_0_engtype_3D", 30.0),
        load("pid_2_luid_0x0_0x1_phys_0_eng_0_engtype_3D", 25.0),
        load("pid_2_luid_0x0_0x1_phys_0_eng_3_engtype_Copy", 40.0),
    ];
    assert_eq!(busiest_engine(loads), Some(55));
    assert_eq!(busiest_engine(vec![]), None);
}
