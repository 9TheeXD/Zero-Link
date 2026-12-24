//! How busy this computer is, from the kernel's files.
use super::nvidia::Nvidia;
use crate::rate;
use core_proto::{Part, SystemAct, SystemState, Temperature};
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::time::Instant;

/// Loads and rates are what happened between two reads.
pub struct Meter {
    root: PathBuf,
    nvidia: Option<Nvidia>,
    can: Vec<SystemAct>,
    last: Sample,
}

struct Sample {
    at: Instant,
    /// Ticks since the start: all, and those with nothing to do.
    cpu: Option<(u64, u64)>,
    /// Bytes: down and up, and read and written.
    net: Option<(u64, u64)>,
    disk: Option<(u64, u64)>,
}

impl Meter {
    pub async fn new() -> Self {
        let can = super::can().await.unwrap_or_default();
        Self::at("/".into(), Nvidia::open(), can)
    }

    fn at(root: PathBuf, nvidia: Option<Nvidia>, can: Vec<SystemAct>) -> Self {
        Self {
            last: Sample::take(&root),
            root,
            nvidia,
            can,
        }
    }

    /// Blocks a little.
    pub fn read(&mut self) -> SystemState {
        let now = Sample::take(&self.root);
        let last = std::mem::replace(&mut self.last, now);
        let now = &self.last;
        let seconds = (now.at - last.at).as_secs_f64();
        let rates = |last: Option<(u64, u64)>, now: Option<(u64, u64)>| {
            let (last, now) = (last?, now?);
            Some((rate(last.0, now.0, seconds)?, rate(last.1, now.1, seconds)?))
        };
        let net = rates(last.net, now.net);
        let disk = rates(last.disk, now.disk);
        let (total, available) = memory(&self.root).unwrap_or_default();
        let (mut loads, celsius) = self.nvidia.as_ref().map(Nvidia::read).unwrap_or_default();
        for card in entries(&self.root.join("sys/class/drm")) {
            loads.extend(number(&card.join("device/gpu_busy_percent")).map(|load| load as u32));
        }
        let mut temperatures = temperatures(&self.root);
        for celsius in celsius {
            warmest(&mut temperatures, Part::Gpu, celsius);
        }
        SystemState {
            cpu: last
                .cpu
                .zip(now.cpu)
                .and_then(|(last, now)| busy(last, now)),
            gpu: loads.into_iter().max(),
            memory_used: total.saturating_sub(available),
            memory_total: total,
            net_down: net.map(|n| n.0),
            net_up: net.map(|n| n.1),
            disk_read: disk.map(|d| d.0),
            disk_write: disk.map(|d| d.1),
            temperatures: temperatures
                .into_iter()
                .map(|(part, celsius)| Temperature {
                    part: part.into(),
                    celsius,
                })
                .collect(),
            can: self.can.iter().map(|act| (*act).into()).collect(),
        }
    }
}

impl Sample {
    fn take(root: &Path) -> Self {
        let cards = hardware(&root.join("sys/class/net")).into_iter();
        let cards = cards.filter_map(|card| {
            let of = |way: &str| number(&card.join("statistics").join(way));
            Some((of("rx_bytes")?, of("tx_bytes")?))
        });
        let disks = hardware(&root.join("sys/block")).into_iter();
        let disks = disks.filter_map(|disk| {
            let numbers = numbers(&fs::read_to_string(disk.join("stat")).ok()?);
            // Always in sectors of this size, whatever the disk has.
            Some((numbers.get(2)? * 512, numbers.get(6)? * 512))
        });
        Self {
            at: Instant::now(),
            cpu: cpu(root),
            net: sum(cards),
            disk: sum(disks),
        }
    }
}

/// None when there are none.
fn sum(pairs: impl Iterator<Item = (u64, u64)>) -> Option<(u64, u64)> {
    pairs.reduce(|sum, one| (sum.0 + one.0, sum.1 + one.1))
}

fn cpu(root: &Path) -> Option<(u64, u64)> {
    let stat = fs::read_to_string(root.join("proc/stat")).ok()?;
    // user, nice, system, idle, waiting for a disk, and more. What guests used is in user already.
    let ticks = numbers(stat.lines().next()?.strip_prefix("cpu ")?);
    let idle = ticks.get(3)? + ticks.get(4)?;
    Some((ticks.iter().take(8).sum(), idle))
}

fn busy(last: (u64, u64), now: (u64, u64)) -> Option<u32> {
    let all = now.0.checked_sub(last.0).filter(|all| *all > 0)?;
    // The kernel's own idle time can go back a little.
    let idle = now.1.saturating_sub(last.1).min(all);
    Some(((all - idle) * 100 / all) as u32)
}

/// All of it, and what programs can still have.
fn memory(root: &Path) -> Option<(u64, u64)> {
    let info = fs::read_to_string(root.join("proc/meminfo")).ok()?;
    let of = |name: &str| {
        let line = info.lines().find_map(|line| line.strip_prefix(name))?;
        Some(numbers(line).first()? * 1024)
    };
    Some((of("MemTotal:")?, of("MemAvailable:")?))
}

fn temperatures(root: &Path) -> BTreeMap<Part, i32> {
    let mut found = BTreeMap::new();
    for chip in entries(&root.join("sys/class/hwmon")) {
        let name = fs::read_to_string(chip.join("name")).unwrap_or_default();
        let part = match name.trim() {
            "coretemp" | "k10temp" | "zenpower" | "cpu_thermal" => Part::Cpu,
            "amdgpu" | "radeon" | "nouveau" | "i915" | "xe" => Part::Gpu,
            "nvme" | "drivetemp" => Part::Disk,
            "acpitz" => Part::Other,
            _ => continue,
        };
        // The first one is that of the whole chip.
        if let Some(millis) = number(&chip.join("temp1_input")) {
            warmest(&mut found, part, (millis / 1000) as i32);
        }
    }
    found
}

fn warmest(found: &mut BTreeMap<Part, i32>, part: Part, celsius: i32) {
    // One that is off or broken says 0 or less, or far more.
    if (1..150).contains(&celsius) {
        let warmest = found.entry(part).or_insert(celsius);
        *warmest = celsius.max(*warmest);
    }
}

/// MAC addresses of the real network cards.
pub fn cards() -> Vec<[u8; 6]> {
    let cards = hardware(Path::new("/sys/class/net")).into_iter();
    let cards = cards.filter_map(|card| mac(&fs::read_to_string(card.join("address")).ok()?));
    cards.collect()
}

fn mac(text: &str) -> Option<[u8; 6]> {
    let bytes = text.trim().split(':').map(|b| u8::from_str_radix(b, 16));
    let bytes: Vec<u8> = bytes.collect::<Result<_, _>>().ok()?;
    let mac = bytes.try_into().ok()?;
    (mac != [0; 6]).then_some(mac)
}

fn entries(folder: &Path) -> Vec<PathBuf> {
    let entries = fs::read_dir(folder).into_iter().flatten().flatten();
    entries.map(|entry| entry.path()).collect()
}

/// Without bridges, tunnels, partitions in files and the like.
fn hardware(folder: &Path) -> Vec<PathBuf> {
    let mut entries = entries(folder);
    entries.retain(|entry| entry.join("device").exists());
    entries
}

fn number(path: &Path) -> Option<u64> {
    fs::read_to_string(path).ok()?.trim().parse().ok()
}

fn numbers(text: &str) -> Vec<u64> {
    let words = text.split_whitespace();
    words.map_while(|word| word.parse().ok()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_what_the_kernel_tells() {
        let dir = tempfile::tempdir().unwrap();
        let put = |path: &str, text: &str| {
            let path = dir.path().join(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(path, text).unwrap();
        };
        put("proc/stat", "cpu  100 0 100 700 100 0 0 0 9 0\ncpu0 1 1\n");
        put(
            "proc/meminfo",
            "MemTotal:  1000 kB\nMemFree: 1 kB\nMemAvailable: 400 kB\n",
        );
        put("sys/class/net/eth0/device/vendor", "");
        put("sys/class/net/eth0/statistics/rx_bytes", "1000\n");
        put("sys/class/net/eth0/statistics/tx_bytes", "5\n");
        // Counts the same bytes again.
        put("sys/class/net/docker0/statistics/rx_bytes", "1000\n");
        put("sys/class/net/docker0/statistics/tx_bytes", "5\n");
        put("sys/class/drm/card1/device/gpu_busy_percent", "42\n");
        put("sys/class/hwmon/hwmon0/name", "k10temp\n");
        put("sys/class/hwmon/hwmon0/temp1_input", "61250\n");
        put("sys/class/hwmon/hwmon1/name", "nvme\n");
        put("sys/class/hwmon/hwmon1/temp1_input", "0\n");
        let mut meter = Meter::at(dir.path().into(), None, vec![SystemAct::Lock]);
        put("proc/stat", "cpu  130 0 120 740 110 0 0 0 9 0\n");
        put("sys/class/net/eth0/statistics/rx_bytes", "900000000\n");
        meter.last.at -= std::time::Duration::from_secs(1);
        let state = meter.read();
        assert_eq!((state.cpu, state.gpu), (Some(50), Some(42)));
        assert_eq!(state.memory_used, 600 * 1024);
        assert_eq!(state.net_up, Some(0));
        let down = state.net_down.unwrap();
        assert!((500_000_000..900_000_000).contains(&down), "{down}");
        // Not a 0: there is no disk to be seen.
        assert_eq!(state.disk_read, None);
        let warm = Temperature {
            part: Part::Cpu.into(),
            celsius: 61,
        };
        assert_eq!(state.temperatures, [warm]);
        assert_eq!(state.can, [SystemAct::Lock as i32]);
    }

    #[test]
    fn this_computer() {
        let mut meter = Meter::at("/".into(), Nvidia::open(), vec![]);
        std::thread::sleep(std::time::Duration::from_millis(100));
        let state = meter.read();
        assert!(state.cpu.is_some() && state.memory_total > 0, "{state:?}");
    }

    #[test]
    fn mac_addresses() {
        assert_eq!(mac("02:fc:00:0a:00:01\n"), Some([2, 252, 0, 10, 0, 1]));
        assert_eq!(mac("00:00:00:00:00:00"), None);
        assert_eq!(mac("80:00:02:08:fe:80:00:00:00:00"), None); // InfiniBand
    }
}
