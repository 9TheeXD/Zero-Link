//! Sound of the default output, through WASAPI in shared mode.
use crate::sound::{Fill, Heard, RATE};
use anyhow::{Context, Result, bail};
use std::sync::{Arc, Weak};
use std::time::{Duration, Instant};
use windows::Win32::Devices::FunctionDiscovery::PKEY_Device_FriendlyName;
use windows::Win32::Foundation::{HANDLE, WAIT_FAILED};
use windows::Win32::Media::Audio::*;
use windows::Win32::System::Com::*;
use windows::Win32::System::Threading::*;
use windows::core::{HSTRING, Owned, PWSTR};

/// Hears what this device plays until dropped. While nothing plays it hears nothing.
pub struct Listener {
    _running: Arc<()>,
}

impl Listener {
    pub fn start(mut heard: Heard) -> Result<Self> {
        let running = spawn(move |running| {
            let result = follow(running, |running| listen(running, &mut heard));
            if let Err(error) = result {
                heard(Err(error));
            }
        })?;
        Ok(Self { _running: running })
    }
}

/// Plays until dropped. After a failure it asks for no more.
pub struct Speaker {
    _running: Arc<()>,
}

impl Speaker {
    pub fn start(fill: Fill) -> Result<Self> {
        Self::on(None, fill)
    }

    /// `output` is the id of a device, None the default one.
    pub fn on(output: Option<String>, mut fill: Fill) -> Result<Self> {
        let running = spawn(move |running| {
            let _ = follow(running, |running| {
                play(running, output.as_deref(), &mut fill)
            });
        })?;
        Ok(Self { _running: running })
    }
}

/// `work` runs on a thread of its own, and should end when the `Arc` is gone.
fn spawn(work: impl FnOnce(&Weak<()>) + Send + 'static) -> Result<Arc<()>> {
    let running = Arc::new(());
    let weak = Arc::downgrade(&running);
    let run = move || {
        // SAFETY: everything from COM is gone when `work` returns.
        unsafe {
            let ready = CoInitializeEx(None, COINIT_MULTITHREADED).is_ok();
            let _ = SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL);
            work(&weak);
            if ready {
                CoUninitialize();
            }
        }
    };
    std::thread::Builder::new()
        .name("sound".into())
        .spawn(run)?;
    Ok(running)
}

/// `work` returns when another output is the default one, and then begins again with that.
fn follow(running: &Weak<()>, mut work: impl FnMut(&Weak<()>) -> Result<()>) -> Result<()> {
    while running.strong_count() > 0 {
        work(running)?;
    }
    Ok(())
}

/// The default output, or a certain one.
struct Output {
    devices: IMMDeviceEnumerator,
    /// Of the default one.
    id: Option<String>,
    checked: Instant,
    client: IAudioClient,
    ready: Owned<HANDLE>,
}

impl Output {
    fn open(output: Option<&str>, flags: u32, buffer: Duration) -> Result<Self> {
        let format = WAVEFORMATEX {
            wFormatTag: 3, // WAVE_FORMAT_IEEE_FLOAT
            nChannels: 2,
            nSamplesPerSec: RATE,
            nAvgBytesPerSec: RATE * 8,
            nBlockAlign: 8,
            wBitsPerSample: 32,
            cbSize: 0,
        };
        let flags = flags
            | AUDCLNT_STREAMFLAGS_EVENTCALLBACK
            | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM
            | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY;
        unsafe {
            let devices: IMMDeviceEnumerator =
                CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
            let device = match output {
                Some(id) => devices.GetDevice(&HSTRING::from(id)),
                None => devices.GetDefaultAudioEndpoint(eRender, eConsole),
            };
            let device = device.context("no sound output")?;
            let client: IAudioClient = device.Activate(CLSCTX_ALL, None)?;
            let buffer = (buffer.as_nanos() / 100) as i64;
            client.Initialize(AUDCLNT_SHAREMODE_SHARED, flags, buffer, 0, &format, None)?;
            let ready = Owned::new(CreateEventW(None, false, false, None)?);
            client.SetEventHandle(*ready)?;
            Ok(Self {
                devices,
                id: output.is_none().then(|| id(&device)).transpose()?,
                checked: Instant::now(),
                client,
                ready,
            })
        }
    }

    /// Until there is work or a moment passed. False when it is not the default output any more.
    fn wait(&mut self) -> Result<bool> {
        unsafe {
            if WaitForSingleObject(*self.ready, 100) == WAIT_FAILED {
                bail!(windows::core::Error::from_thread());
            }
            let Some(before) = &self.id else {
                return Ok(true);
            };
            if self.checked.elapsed() < Duration::from_millis(500) {
                return Ok(true);
            }
            self.checked = Instant::now();
            let default = self.devices.GetDefaultAudioEndpoint(eRender, eConsole)?;
            Ok(id(&default)? == *before)
        }
    }
}

fn id(device: &IMMDevice) -> Result<String> {
    unsafe {
        let id: PWSTR = device.GetId()?;
        let text = id.to_string();
        CoTaskMemFree(Some(id.0.cast()));
        Ok(text?)
    }
}

/// The id of the output that VB-CABLE makes. What plays there comes out of its microphone.
pub fn cable() -> Result<String> {
    unsafe {
        // Until the end of this function on this thread, which may have it already.
        let ready = CoInitializeEx(None, COINIT_MULTITHREADED).is_ok();
        let found = || -> Result<String> {
            let devices: IMMDeviceEnumerator =
                CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
            let outputs = devices.EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE)?;
            for i in 0..outputs.GetCount()? {
                let device = outputs.Item(i)?;
                let about = device.OpenPropertyStore(STGM_READ)?;
                let name = about.GetValue(&PKEY_Device_FriendlyName)?;
                if name.to_string().starts_with("CABLE Input") {
                    return id(&device);
                }
            }
            bail!("VB-CABLE is not installed")
        }();
        if ready {
            CoUninitialize();
        }
        found
    }
}

fn listen(running: &Weak<()>, heard: &mut Heard) -> Result<()> {
    let mut output = Output::open(
        None,
        AUDCLNT_STREAMFLAGS_LOOPBACK,
        Duration::from_millis(200),
    )?;
    unsafe {
        let capture: IAudioCaptureClient = output.client.GetService()?;
        output.client.Start()?;
        while running.strong_count() > 0 && output.wait()? {
            while capture.GetNextPacketSize()? > 0 {
                let (mut data, mut frames, mut flags) = (std::ptr::null_mut(), 0, 0);
                capture.GetBuffer(&mut data, &mut frames, &mut flags, None, None)?;
                let size = 2 * frames as usize;
                if flags & AUDCLNT_BUFFERFLAGS_SILENT.0 as u32 != 0 || data.is_null() {
                    heard(Ok(&vec![0.0; size]));
                } else {
                    heard(Ok(std::slice::from_raw_parts(data.cast(), size)));
                }
                capture.ReleaseBuffer(frames)?;
            }
        }
    }
    Ok(())
}

fn play(running: &Weak<()>, output: Option<&str>, fill: &mut Fill) -> Result<()> {
    // Windows takes the shortest buffer that works.
    let mut output = Output::open(output, 0, Duration::ZERO)?;
    unsafe {
        let size = output.client.GetBufferSize()?;
        let render: IAudioRenderClient = output.client.GetService()?;
        let mut feed = |client: &IAudioClient| -> Result<()> {
            let free = size.saturating_sub(client.GetCurrentPadding()?);
            if free > 0 {
                let data = render.GetBuffer(free)?;
                fill(std::slice::from_raw_parts_mut(
                    data.cast(),
                    2 * free as usize,
                ));
                render.ReleaseBuffer(free, 0)?;
            }
            Ok(())
        };
        feed(&output.client)?;
        output.client.Start()?;
        while running.strong_count() > 0 && output.wait()? {
            feed(&output.client)?;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;
    use std::thread::sleep;

    /// Needs an output, and says when there is none.
    #[test]
    fn it_hears_what_plays_here() {
        let loudest = Arc::new(Mutex::new(Ok(0f32)));
        let heard = loudest.clone();
        let heard: Heard = Box::new(move |samples| {
            let mut loudest = heard.lock().unwrap();
            *loudest = match (samples, &*loudest) {
                (Ok(samples), Ok(before)) => {
                    Ok(samples.iter().fold(*before, |a, b| a.max(b.abs())))
                }
                (Err(error), _) => Err(format!("{error:#}")),
                (_, Err(error)) => Err(error.clone()),
            };
        });
        let listener = Listener::start(heard).unwrap();
        let mut time = 0;
        let tone: Fill = Box::new(move |out| {
            for both in out.as_chunks_mut::<2>().0 {
                both.fill((time as f32 * 0.06).sin() / 2.0);
                time += 1;
            }
        });
        let speaker = Speaker::start(tone).unwrap();
        for _ in 0..100 {
            sleep(Duration::from_millis(50));
            match &*loudest.lock().unwrap() {
                Ok(loudest) if *loudest > 0.4 => break,
                Ok(_) => {}
                Err(error) => return eprintln!("skipped: {error}"),
            }
        }
        assert!(*loudest.lock().unwrap().as_ref().unwrap() > 0.4);
        drop(speaker);
        sleep(Duration::from_millis(300));
        *loudest.lock().unwrap() = Ok(0.0);
        sleep(Duration::from_millis(300));
        assert!(*loudest.lock().unwrap().as_ref().unwrap() < 0.01);
        drop(listener);
    }
}
