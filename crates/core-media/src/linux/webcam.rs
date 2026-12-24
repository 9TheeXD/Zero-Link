//! Pictures and sound of another device as a camera and a microphone that any program here can use.
//! PipeWire has both without anything to install. Programs that only know Video4Linux need the
//! kernel module v4l2loopback, which the owner installs.
use super::encode::Pipeline;
use super::sound::Speaker;
use crate::linux_decode::Surface;
use crate::sound::Fill;
use anyhow::{Context, Result, anyhow, ensure};
use gstreamer as gst;
use gstreamer::prelude::*;
use gstreamer_app::{AppSink, AppSinkCallbacks, AppSrc};
use std::fs::{File, OpenOptions};
use std::io::Write;
use std::os::fd::AsRawFd;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};

/// What programs call it.
const NAME: &str = "Zero Link";
const SINK: &str = "zero_link_phone";
const SOURCE: &str = "zero_link_microphone";

/// Whether GStreamer can give PipeWire a camera.
pub fn has_camera() -> bool {
    super::look_again() && super::has("pipewiresink")
}

/// Whether there is a camera for programs that do not ask PipeWire.
pub fn has_loopback() -> bool {
    !loopbacks().is_empty()
}

/// Whether `Microphone::open` has what it needs.
pub fn has_microphone() -> bool {
    pactl(&["info"]).is_ok()
}

/// The devices of v4l2loopback, which nothing else has this file for.
fn loopbacks() -> Vec<PathBuf> {
    let devices = std::fs::read_dir("/sys/devices/virtual/video4linux");
    let devices = devices.into_iter().flatten().flatten();
    let ours = devices.filter(|device| device.path().join("max_openers").exists());
    ours.map(|device| PathBuf::from("/dev").join(device.file_name()))
        .collect()
}

/// Tells the device what pictures `write` brings from now on. (`v4l2sink` does it too, but with
/// libraries that the AppImage would have to bring, not all under a licence that fits.)
fn open_loopback(device: &Path, size: (u32, u32)) -> Result<File> {
    /// `v4l2_format` of a 64-bit system: a union of 200 bytes at 8, here with `v4l2_pix_format`.
    #[repr(C, align(8))]
    struct Format {
        kind: u32,
        _gap: u32,
        fields: [u32; 50],
    }
    const VIDIOC_S_FMT: libc::Ioctl = 0xc0d0_5605_u32 as libc::Ioctl;
    const OUTPUT: u32 = 2;
    const PROGRESSIVE: u32 = 1;
    const SRGB: u32 = 8;
    const _: () = assert!(size_of::<Format>() == 0xd0);

    let file = OpenOptions::new().read(true).write(true).open(device)?;
    let (width, height) = size;
    let mut fields = [0; 50];
    let (stride, bytes) = (width * 2, width * 2 * height);
    let yuyv = u32::from_le_bytes(*b"YUYV");
    fields[..7].copy_from_slice(&[width, height, yuyv, PROGRESSIVE, stride, bytes, SRGB]);
    let mut format = Format {
        kind: OUTPUT,
        _gap: 0,
        fields,
    };
    // SAFETY: the kernel reads and writes the bytes whose count is in the request.
    let done = unsafe { libc::ioctl(file.as_raw_fd(), VIDIOC_S_FMT, &mut format) };
    ensure!(done == 0, std::io::Error::last_os_error());
    // It answers with what it keeps, which another program can have fixed.
    ensure!(
        format.fields[..3] == fields[..3] && format.fields[5] == bytes,
        "the camera device has another format"
    );
    Ok(file)
}

/// Each whole picture is one `write`.
fn write_to(sink: &AppSink, mut device: File) {
    let new_sample = move |sink: &AppSink| {
        let sample = sink.pull_sample().map_err(|_| gst::FlowError::Eos)?;
        let picture = sample.buffer().and_then(|b| b.map_readable().ok());
        let picture = picture.ok_or(gst::FlowError::Error)?;
        device
            .write_all(&picture)
            .map_err(|_| gst::FlowError::Error)?;
        Ok(gst::FlowSuccess::Ok)
    };
    sink.set_callbacks(AppSinkCallbacks::builder().new_sample(new_sample).build());
}

/// Where programs find the pictures.
enum Way {
    PipeWire,
    Loopback(PathBuf),
}

struct Output {
    pipeline: Pipeline,
    source: AppSrc,
    way: Way,
    started: Instant,
    /// How often it had to start again right away.
    failures: u32,
}

impl Output {
    fn start(size: (u32, u32), way: Way) -> Result<Self> {
        let (width, height) = size;
        // Without a pool PipeWire's own memory is used for a moment only: it takes that away when a program
        // leaves, whatever is still being written there.
        // shortcut: a crash when that moment is hit, as the element copies without a lock; give PipeWire
        // the pictures without GStreamer if that is ever seen.
        let sink = match way {
            Way::PipeWire => "identity drop-allocation=true ! pipewiresink mode=provide",
            Way::Loopback(_) => "appsink",
        };
        // Always live and never late: a program that is slow or absent misses pictures.
        let pipeline = Pipeline::new(&format!(
            "appsrc name=in format=time is-live=true do-timestamp=true max-buffers=1 leaky-type=downstream \
             ! videoconvertscale add-borders=true n-threads=2 \
             ! video/x-raw,format=YUY2,width={width},height={height},pixel-aspect-ratio=1/1 \
             ! queue max-size-buffers=1 max-size-bytes=0 max-size-time=0 leaky=downstream \
             ! {sink} name=out sync=false"
        ))?;
        match &way {
            Way::PipeWire => {
                let properties = gst::Structure::builder("properties")
                    .field("media.class", "Video/Source")
                    .field("media.role", "Camera")
                    .field("node.name", "zero-link-camera")
                    .field("node.description", NAME)
                    .build();
                let sink: gst::Element = pipeline.element("out")?;
                sink.set_property("stream-properties", properties);
            }
            Way::Loopback(device) => {
                write_to(&pipeline.element("out")?, open_loopback(device, size)?);
            }
        }
        pipeline.play()?;
        let source = pipeline.element("in")?;
        Ok(Self {
            pipeline,
            source,
            way,
            started: Instant::now(),
            failures: 0,
        })
    }
}

/// A camera until dropped. It keeps its size, whatever the pictures have: programs ask only once.
pub struct Webcam {
    outputs: Vec<Output>,
    size: (u32, u32),
    seen: (u32, u32),
}

impl Webcam {
    pub fn start(size: (u32, u32)) -> Result<Self> {
        gst::init().context("GStreamer does not work here")?;
        let shared = Output::start(size, Way::PipeWire);
        // The first that takes it: another program may have the others.
        let mut looped = loopbacks().into_iter();
        let looped = looped.find_map(|device| Output::start(size, Way::Loopback(device)).ok());
        let outputs = match (shared, looped) {
            (Err(error), None) => return Err(error),
            (shared, looped) => shared.ok().into_iter().chain(looped).collect(),
        };
        Ok(Self {
            outputs,
            size,
            seen: (0, 0),
        })
    }

    /// Fails once nothing here takes pictures any more.
    pub fn push(&mut self, surface: &Surface) -> Result<()> {
        let mut last = None;
        for output in std::mem::take(&mut self.outputs) {
            let Some(error) = output.pipeline.has_failed() else {
                self.outputs.push(output);
                continue;
            };
            last = Some(error);
            // PipeWire 1.4 calls it a failure when the last program leaves. The next one finds it again.
            let failures = match output.started.elapsed() > Duration::from_secs(10) {
                true => 0,
                false => output.failures + 1,
            };
            if failures > 20 {
                continue;
            }
            let Output { way, pipeline, .. } = output;
            // The next one has the same name.
            drop(pipeline);
            match Output::start(self.size, way) {
                Ok(again) => self.outputs.push(Output { failures, ..again }),
                Err(error) => last = Some(error),
            }
            self.seen = (0, 0);
        }
        if self.outputs.is_empty() {
            return Err(last.unwrap_or_else(|| anyhow!("no camera")));
        }
        let picture = surface.picture();
        let size = (picture.width, picture.height);
        if size != self.seen {
            self.seen = size;
            let caps = gst::Caps::builder("video/x-raw")
                .field("format", "RGBA")
                .field("width", i32::try_from(size.0)?)
                .field("height", i32::try_from(size.1)?)
                .field("framerate", gst::Fraction::new(30, 1))
                .build();
            for Output { source, .. } in &self.outputs {
                source.set_caps(Some(&caps));
            }
        }
        let buffer = surface.buffer();
        for Output { source, .. } in &self.outputs {
            // Only refused while it stops.
            let _ = source.push_buffer(buffer.clone());
        }
        Ok(())
    }
}

/// A microphone until dropped, silent while nothing plays to it.
pub struct Microphone(Vec<String>);

impl Microphone {
    /// Blocks a little.
    // shortcut: also adds an output that nobody needs to see, because sound that a program gives
    // PipeWire by itself had gaps; try `pipewiresink mode=provide` again with a later PipeWire.
    pub fn open() -> Result<Self> {
        // Of an app that did not end by itself.
        for module in pactl(&["list", "short", "modules"])?.lines() {
            let ours = [SINK, SOURCE].map(|name| format!("_name={name} "));
            if ours.iter().any(|name| format!("{module} ").contains(name)) {
                let id = module.split_whitespace().next().unwrap_or_default();
                let _ = pactl(&["unload-module", id]);
            }
        }
        let mut modules = Self(Vec::new());
        // Browsers do not list the monitor of an output, so a source goes on top.
        for module in [
            [
                "module-null-sink".into(),
                format!("sink_name={SINK} "),
                "rate=48000".into(),
                "channels=2".into(),
                "sink_properties=device.description=\"Zero_Link\" priority.session=1".into(),
            ],
            [
                "module-remap-source".into(),
                format!("source_name={SOURCE} "),
                format!("master={SINK}.monitor"),
                "remix=no".into(),
                "source_properties=device.description=\"Zero_Link\"".into(),
            ],
        ] {
            let mut arguments = vec!["load-module"];
            arguments.extend(module.iter().map(|argument| argument.trim()));
            modules.0.push(pactl(&arguments)?.trim().to_owned());
        }
        Ok(modules)
    }

    pub fn play(&self, fill: Fill) -> Result<Speaker> {
        Speaker::on(Some(SINK), fill)
    }
}

impl Drop for Microphone {
    fn drop(&mut self) {
        for id in self.0.iter().rev() {
            let _ = pactl(&["unload-module", id]);
        }
    }
}

fn pactl(arguments: &[&str]) -> Result<String> {
    let output = Command::new("pactl").args(arguments).output();
    let output = output.context("pactl is not installed")?;
    let error = String::from_utf8_lossy(&output.stderr);
    ensure!(output.status.success(), "pactl: {}", error.trim());
    Ok(String::from_utf8(output.stdout)?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{Duration, Instant};

    /// Red on the left, blue on the right.
    fn picture(width: u32, height: u32) -> Surface {
        let row: Vec<u8> = (0..width)
            .flat_map(|x| match x < width / 2 {
                true => [255, 0, 0, 255],
                false => [0, 0, 255, 255],
            })
            .collect();
        Surface::Copied(row.repeat(height as usize), width, height)
    }

    #[test]
    fn a_device_gets_whole_pictures() {
        gst::init().unwrap();
        let (mut read, write) = std::io::pipe().unwrap();
        let pipeline = "appsrc name=in format=time caps=video/x-raw,format=YUY2,width=640,height=360 \
                        ! appsink name=out sync=false";
        let pipeline = Pipeline::new(pipeline).unwrap();
        write_to(
            &pipeline.element("out").unwrap(),
            File::from(std::os::fd::OwnedFd::from(write)),
        );
        pipeline.play().unwrap();
        let source: AppSrc = pipeline.element("in").unwrap();
        let picture: Vec<u8> = (0..640 * 360 * 2).map(|i| i as u8).collect();
        let sent = gst::Buffer::from_slice(picture.clone());
        source.push_buffer(sent).unwrap();
        let mut got = vec![0; picture.len()];
        std::io::Read::read_exact(&mut read, &mut got).unwrap();
        assert!(got == picture);
        // Neither a file nor another device is taken for a camera.
        assert!(open_loopback(Path::new("/dev/null"), (640, 360)).is_err());
    }

    /// Needs PipeWire with a session manager, and says when there is none.
    #[test]
    fn programs_see_the_camera_and_its_size_stays() {
        let mut webcam = match Webcam::start((1280, 720)) {
            Ok(webcam) if !loopbacks().is_empty() || std::env::var_os("ZL_PIPEWIRE").is_some() => {
                webcam
            }
            Ok(_) => return eprintln!("skipped: set ZL_PIPEWIRE where PipeWire runs"),
            Err(error) => return eprintln!("skipped: {error:#}"),
        };
        // It appears with the first picture, and PipeWire tells everybody.
        let appear = |webcam: &mut Webcam| {
            for _ in 0..20 {
                webcam.push(&picture(1920, 1080)).unwrap();
                std::thread::sleep(Duration::from_millis(50));
            }
        };
        appear(&mut webcam);
        // Again and again: a program that left must not have broken it for the next one.
        for (width, height) in [(1920, 1080), (720, 1280), (1280, 720)] {
            if (width, height) == (1280, 720) {
                // As PipeWire 1.4 does it.
                let sink: gst::Element = webcam.outputs[0].pipeline.element("out").unwrap();
                gst::element_error!(sink, gst::ResourceError::NotFound, ["all buffers are gone"]);
                appear(&mut webcam);
            }
            let surface = picture(width, height);
            let program = gst::parse::launch(
                "pipewiresrc target-object=zero-link-camera ! videoconvert \
                 ! video/x-raw,format=RGB ! appsink name=out sync=false max-buffers=1 drop=true",
            );
            let program = program.unwrap().downcast::<gst::Pipeline>().unwrap();
            let out = program.by_name("out").unwrap();
            let out = out.downcast::<gstreamer_app::AppSink>().unwrap();
            let _ = program.set_state(gst::State::Playing);
            let (start, mut matched) = (Instant::now(), false);
            while !matched && start.elapsed() < Duration::from_secs(10) {
                webcam.push(&surface).unwrap();
                std::thread::sleep(Duration::from_millis(30));
                let Some(sample) = out.try_pull_sample(gst::ClockTime::ZERO) else {
                    continue;
                };
                let caps = sample.caps().unwrap().structure(0).unwrap();
                assert_eq!(caps.get::<i32>("width"), Ok(1280));
                assert_eq!(caps.get::<i32>("height"), Ok(720));
                let data = sample.buffer().unwrap().map_readable().unwrap();
                let at = |x: usize| {
                    let i = (360 * 1280 + x) * 3;
                    let pixel = &data[i..i + 3];
                    [pixel[0] > 128, pixel[1] > 128, pixel[2] > 128]
                };
                let (red, blue, black) = ([true, false, false], [false, false, true], [false; 3]);
                // An upright picture gets borders.
                let edges = if width > height {
                    [red, blue]
                } else {
                    [black; 2]
                };
                matched = [at(100), at(600), at(680), at(1180)] == [edges[0], red, blue, edges[1]];
            }
            let _ = program.set_state(gst::State::Null);
            assert!(matched, "{width} x {height} did not arrive");
        }
    }

    /// Needs a sound server, and says when there is none.
    #[tokio::test(flavor = "multi_thread")]
    async fn programs_hear_the_microphone_and_nothing_stays_behind() {
        let modules = || pactl(&["list", "short", "modules"]).unwrap_or_default();
        let first = match Microphone::open() {
            Ok(microphone) => microphone,
            Err(error) => return eprintln!("skipped: {error:#}"),
        };
        // As after a crash.
        std::mem::forget(first);
        let microphone = Microphone::open().unwrap();
        assert_eq!(modules().matches(SINK).count(), 2, "{}", modules());
        let mut time = 0;
        let tone: Fill = Box::new(move |out| {
            for both in out.as_chunks_mut::<2>().0 {
                both.fill((time as f32 * 0.06).sin() / 2.0);
                time += 1;
            }
        });
        let _speaker = microphone.play(tone).unwrap();
        let program = Pipeline::new(&format!(
            "pulsesrc device={SOURCE} ! audio/x-raw,format=S16LE,channels=1 ! appsink name=out sync=false"
        ));
        let program = program.unwrap();
        let out: gstreamer_app::AppSink = program.element("out").unwrap();
        program.play().unwrap();
        let start = Instant::now();
        let mut loudest = 0;
        while loudest < 10_000 && start.elapsed() < Duration::from_secs(10) {
            let Some(sample) = out.try_pull_sample(gst::ClockTime::from_mseconds(200)) else {
                continue;
            };
            let data = sample.buffer().unwrap().map_readable().unwrap();
            let samples = data.as_chunks().0.iter().map(|s| i16::from_le_bytes(*s));
            loudest = samples.map(i16::unsigned_abs).fold(loudest, u16::max);
        }
        assert!(loudest >= 10_000, "{loudest}");
        drop(microphone);
        assert!(!modules().contains(SINK), "{}", modules());
    }
}
