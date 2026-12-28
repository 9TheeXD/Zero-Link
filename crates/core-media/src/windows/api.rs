use super::capture;
use super::elsewhere::Elsewhere;
use crate::{Display, Output, Settings};
use anyhow::{Context, Result};
use std::collections::VecDeque;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};
use std::sync::{Arc, Mutex, mpsc};
use std::thread::JoinHandle;
use std::time::Duration;
use windows::Win32::Devices::Display::*;
use windows::Win32::Foundation::{ERROR_SUCCESS, LUID};
use windows::Win32::Graphics::Dxgi::*;
use windows::Win32::System::Performance::{QueryPerformanceCounter, QueryPerformanceFrequency};
use windows::Win32::UI::HiDpi::*;

/// Every display that shows a part of the desktop.
pub fn displays() -> Result<Vec<Display>> {
    let names = monitors();
    let labels = super::desktop::labels();
    // In real pixels, whatever the caller does about scaling.
    let before =
        unsafe { SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) };
    let displays = unsafe { CreateDXGIFactory1::<IDXGIFactory1>() }.map(|factory| {
        outputs(&factory)
            .filter_map(|(_, output)| unsafe { output.GetDesc() }.ok())
            .map(|desc| {
                let id = text(&desc.DeviceName);
                let area = desc.DesktopCoordinates;
                let label = labels.iter().find(|(ours, _)| *ours == id);
                let named = names.iter().find(|m| m.device == id && !m.name.is_empty());
                Display {
                    // A built-in panel often has no name, then this is DISPLAY1.
                    name: label
                        .map(|(_, label)| label)
                        .or(named.map(|m| &m.name))
                        .map_or(id.trim_start_matches(r"\\.\"), |name| name)
                        .into(),
                    id,
                    width: (area.right - area.left) as u32,
                    height: (area.bottom - area.top) as u32,
                    primary: (area.left, area.top) == (0, 0),
                }
            })
            .collect()
    });
    unsafe { SetThreadDpiAwarenessContext(before) };
    displays.context("list displays")
}

/// Captures one display until dropped.
pub struct Capture {
    control: Arc<Control>,
    thread: Option<JoinHandle<()>>,
}

impl Capture {
    /// `ready` is asked before each encode, and again until it takes the newest image. `output`
    /// runs on the capture thread and must not block. An error is the last thing it gets.
    pub fn start(
        display: &str,
        settings: Settings,
        ready: impl Fn() -> bool + Send + 'static,
        output: impl FnMut(Result<Output>) + Send + 'static,
    ) -> Result<Self> {
        Self::start_with(display, settings, ready, output, None)
    }

    /// `elsewhere` shows the display while Windows keeps it from this process.
    pub fn start_with(
        display: &str,
        settings: Settings,
        ready: impl Fn() -> bool + Send + 'static,
        mut output: impl FnMut(Result<Output>) + Send + 'static,
        elsewhere: Option<Box<dyn Elsewhere>>,
    ) -> Result<Self> {
        // They come from the viewer.
        let settings = Settings {
            // Hardware encoders end at 4096 for H.264.
            max_size: settings.max_size.clamp(256, 4096),
            fps: settings.fps.clamp(1, 240),
            bits_per_second: bitrate(settings.bits_per_second),
            ..settings
        };
        let control = Arc::new(Control::default());
        let shared = control.clone();
        let display = display.to_owned();
        let (started, result) = mpsc::channel();
        let thread = std::thread::Builder::new()
            .name("capture".into())
            .spawn(move || {
                let started = |result| {
                    let _ = started.send(result);
                };
                if let Err(e) = capture::run(
                    &display,
                    settings,
                    &shared,
                    started,
                    ready,
                    &mut output,
                    elsewhere,
                ) {
                    output(Err(e));
                }
            })?;
        result.recv().context("the capture thread died")??;
        Ok(Self {
            control,
            thread: Some(thread),
        })
    }

    pub fn request_keyframe(&self) {
        self.control.keyframe.store(true, Relaxed);
    }

    pub fn set_bitrate(&self, bits_per_second: u32) {
        self.control
            .bitrate
            .store(bitrate(bits_per_second), Relaxed);
    }

    /// Takes the timings since the last call.
    pub fn stats(&self) -> Stats {
        let mut stats = self.control.stats.lock().unwrap_or_else(|e| e.into_inner());
        let timings = std::mem::take(&mut stats.timings);
        Stats {
            timings,
            ..stats.clone()
        }
    }
}

impl Drop for Capture {
    fn drop(&mut self) {
        self.control.stop.store(true, Relaxed);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

/// What the capture is doing, to find out why it is slow.
#[derive(Clone, Debug, Default)]
pub struct Stats {
    pub encoder: String,
    /// Frames the encoder keeps back. Each costs a frame of delay.
    pub held: usize,
    /// Of the display, before rotation and scaling.
    pub size: (u32, u32),
    /// Encoders that failed and settings they refused.
    pub notes: Vec<String>,
    /// The newest frames that showed a change.
    pub timings: VecDeque<Timing>,
}

impl Stats {
    pub(super) const KEPT: usize = 1024;
}

#[derive(Clone, Copy, Debug)]
pub struct Timing {
    /// From the change on the screen until its conversion started.
    pub wait: Duration,
    /// Only handing the conversion to the GPU. Its run time is part of `encode`.
    pub convert: Duration,
    pub encode: Duration,
}

#[derive(Default)]
pub(super) struct Control {
    pub stop: AtomicBool,
    pub keyframe: AtomicBool,
    /// Zero when there is nothing to change.
    pub bitrate: AtomicU32,
    pub stats: Mutex<Stats>,
}

/// Below this the software encoder fails, and zero means "no change" in `Control`.
fn bitrate(bits_per_second: u32) -> u32 {
    bits_per_second.clamp(100_000, 500_000_000)
}

pub(super) fn outputs(
    factory: &IDXGIFactory1,
) -> impl Iterator<Item = (IDXGIAdapter1, IDXGIOutput)> {
    (0..)
        .map_while(|i| unsafe { factory.EnumAdapters1(i) }.ok())
        .flat_map(|adapter| {
            (0..).map_while(move |i| {
                let output = unsafe { adapter.EnumOutputs(i) }.ok()?;
                Some((adapter.clone(), output))
            })
        })
        .filter(|(_, output)| {
            unsafe { output.GetDesc() }.is_ok_and(|desc| desc.AttachedToDesktop.as_bool())
        })
}

pub(super) fn text(wide: &[u16]) -> String {
    let len = wide.iter().position(|&c| c == 0).unwrap_or(wide.len());
    String::from_utf16_lossy(&wide[..len])
}

pub(super) struct Monitor {
    /// The same name as in DXGI, like `\\.\DISPLAY1`.
    pub device: String,
    pub name: String,
    /// Linear value of white on an HDR desktop, 1.0 is 80 nits.
    pub white: f32,
}

/// Empty when Windows does not tell, for example while the displays change.
pub(super) fn monitors() -> Vec<Monitor> {
    let (mut paths, mut modes) = (0, 0);
    unsafe {
        if GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &mut paths, &mut modes)
            != ERROR_SUCCESS
        {
            return Vec::new();
        }
        let mut path_list = vec![DISPLAYCONFIG_PATH_INFO::default(); paths as usize];
        let mut mode_list = vec![DISPLAYCONFIG_MODE_INFO::default(); modes as usize];
        let result = QueryDisplayConfig(
            QDC_ONLY_ACTIVE_PATHS,
            &mut paths,
            path_list.as_mut_ptr(),
            &mut modes,
            mode_list.as_mut_ptr(),
            None,
        );
        if result != ERROR_SUCCESS {
            return Vec::new();
        }
        path_list.truncate(paths as usize);
        path_list
            .iter()
            .filter_map(|path| {
                let (source, target) = (&path.sourceInfo, &path.targetInfo);
                let mut device = DISPLAYCONFIG_SOURCE_DEVICE_NAME {
                    header: header::<DISPLAYCONFIG_SOURCE_DEVICE_NAME>(
                        DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME,
                        source.adapterId,
                        source.id,
                    ),
                    ..Default::default()
                };
                let mut name = DISPLAYCONFIG_TARGET_DEVICE_NAME {
                    header: header::<DISPLAYCONFIG_TARGET_DEVICE_NAME>(
                        DISPLAYCONFIG_DEVICE_INFO_GET_TARGET_NAME,
                        target.adapterId,
                        target.id,
                    ),
                    ..Default::default()
                };
                let mut white = DISPLAYCONFIG_SDR_WHITE_LEVEL {
                    header: header::<DISPLAYCONFIG_SDR_WHITE_LEVEL>(
                        DISPLAYCONFIG_DEVICE_INFO_GET_SDR_WHITE_LEVEL,
                        target.adapterId,
                        target.id,
                    ),
                    ..Default::default()
                };
                if DisplayConfigGetDeviceInfo((&raw mut device).cast()) != 0 {
                    return None;
                }
                // These leave their zeros when they fail.
                DisplayConfigGetDeviceInfo((&raw mut name).cast());
                DisplayConfigGetDeviceInfo((&raw mut white).cast());
                Some(Monitor {
                    device: text(&device.viewGdiDeviceName),
                    name: text(&name.monitorFriendlyDeviceName),
                    white: match white.SDRWhiteLevel {
                        0 => 1.0,
                        level => level as f32 / 1000.0,
                    },
                })
            })
            .collect()
    }
}

fn header<T>(
    kind: DISPLAYCONFIG_DEVICE_INFO_TYPE,
    adapter: LUID,
    id: u32,
) -> DISPLAYCONFIG_DEVICE_INFO_HEADER {
    DISPLAYCONFIG_DEVICE_INFO_HEADER {
        r#type: kind,
        size: size_of::<T>() as u32,
        adapterId: adapter,
        id,
    }
}

/// Microseconds on the performance counter, which duplication also uses for its times.
pub(super) mod clock {
    use super::*;

    pub fn now() -> u64 {
        let mut ticks = 0;
        // Neither call fails since Windows XP.
        let _ = unsafe { QueryPerformanceCounter(&mut ticks) };
        micros(ticks)
    }

    pub fn micros(ticks: i64) -> u64 {
        let mut per_second = 1;
        let _ = unsafe { QueryPerformanceFrequency(&mut per_second) };
        (ticks as u128 * 1_000_000 / per_second as u128) as u64
    }
}
