//! Screen capture on Wayland: the desktop's portal asks the owner, PipeWire brings the pictures and
//! GStreamer encodes them.
// shortcut: pictures come through main memory, and the desktop draws the cursor into them, so a
// viewer cannot follow it when zoomed in. Take DMA-BUFs and cursor metadata with a PipeWire client
// of our own when 4K displays or that matter.
mod encode;
pub mod extra;
// Shared with Windows, which uses more of them. Tests compile both.
#[allow(dead_code, clippy::duplicate_mod)]
#[path = "windows/nal.rs"]
mod nal;
#[allow(dead_code, clippy::duplicate_mod)]
#[path = "windows/plan.rs"]
mod plan;
mod portal;
pub mod sound;
#[cfg(test)]
mod tests;
pub mod webcam;

use crate::mode::Mode;
use crate::stream::{Control, End, Ready, Sink};
use crate::{Display, Frame, Output, Settings};
use anyhow::{Context, Result, ensure};
use core_input::Output as Monitor;
use encode::{Encoder, Pipeline};
use gstreamer as gst;
use gstreamer::prelude::*;
use gstreamer_app::{AppSink, AppSinkCallbacks};
use gstreamer_video::VideoInfo;
use portal::Memory;
use std::os::fd::AsRawFd;
use std::path::{Path, PathBuf};
use std::pin::pin;
use std::sync::Arc;
use std::thread::JoinHandle;
use std::time::{Duration, Instant};
use tokio::sync::{mpsc, oneshot, watch};
use tokio::time::{sleep, timeout};

/// Whether GStreamer has the source that brings the picture of a shared screen.
pub fn has_source() -> bool {
    look_again() && has("pipewiresrc")
}

/// Whether GStreamer has an H.264 encoder and a decoder.
pub fn has_codecs() -> bool {
    look_again() && encode::elements().any(has) && crate::linux_decode::elements().any(has)
}

/// They may have been installed since this app started.
fn look_again() -> bool {
    gst::init().is_ok() && gst::Registry::update().is_ok()
}

fn has(element: &str) -> bool {
    gst::ElementFactory::find(element).is_some()
}

/// Every display. The primary one is what the owner agreed to last.
pub fn displays(memory: &Path) -> Result<Vec<Display>> {
    let agreed = Memory::read(memory);
    let monitors = core_input::outputs()?;
    let chosen = agreed
        .newest()
        .and_then(|name| monitors.iter().position(|m| m.name == name));
    let corner = monitors.iter().position(|m| (m.x, m.y) == (0, 0));
    let primary = chosen.or(corner).unwrap_or(0);
    Ok(monitors
        .iter()
        .enumerate()
        .map(|(i, m)| display(m, i == primary))
        .collect())
}

fn display(monitor: &Monitor, primary: bool) -> Display {
    let name = match &monitor.description[..] {
        // Desktops describe all that they make in the same words.
        _ if extra::current(&monitor.name).is_some() => &monitor.name,
        "" => &monitor.name,
        description => description,
    };
    Display {
        id: monitor.name.clone(),
        name: name.to_owned(),
        width: monitor.pixels.0.max(0) as u32,
        height: monitor.pixels.1.max(0) as u32,
        primary,
    }
}

/// Captures one display until dropped.
pub struct Capture {
    controls: mpsc::UnboundedSender<Control>,
    stop: Option<oneshot::Sender<()>>,
    thread: Option<JoinHandle<()>>,
}

impl Capture {
    /// Returns at once, because the desktop may ask its owner first; errors after that go to
    /// `output` too. What the owner agreed to is kept in the file `memory`. When they chose other
    /// displays, `output` gets `Output::Displays` with those, and nothing after it.
    pub fn start(
        memory: PathBuf,
        display: &str,
        settings: Settings,
        ready: Ready,
        output: Sink,
    ) -> Result<Self> {
        let display = display.to_owned();
        Self::spawn(settings, ready, output, async move |recorder| {
            recorder.screen(&memory, &display).await
        })
    }

    /// Of a GStreamer source instead of the screen, for tests.
    pub fn of_source(source: &str, settings: Settings, ready: Ready, output: Sink) -> Result<Self> {
        let source = source.to_owned();
        Self::spawn(settings, ready, output, async move |recorder| {
            recorder.record(&Source::start(&source)?, None).await
        })
    }

    fn spawn(
        settings: Settings,
        ready: Ready,
        output: Sink,
        work: impl AsyncFnOnce(&mut Recorder) -> Result<()> + Send + 'static,
    ) -> Result<Self> {
        gst::init().context("GStreamer does not work here")?;
        let runtime = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()?;
        let (controls, control) = mpsc::unbounded_channel();
        let (stop, stopped) = oneshot::channel();
        // They come from the viewer.
        let settings = Settings {
            max_size: settings.max_size.clamp(256, 4096),
            fps: settings.fps.clamp(1, 240),
            ..settings
        };
        let mut recorder = Recorder {
            settings,
            ready,
            output,
            controls: control,
        };
        let run = move || {
            let result = runtime.block_on(async {
                tokio::select! {
                    _ = stopped => Ok(()),
                    result = work(&mut recorder) => result,
                }
            });
            if let Err(error) = result {
                (recorder.output)(Err(error));
            }
        };
        let thread = std::thread::Builder::new()
            .name("capture".into())
            .spawn(run)?;
        Ok(Self {
            controls,
            stop: Some(stop),
            thread: Some(thread),
        })
    }

    pub fn control(&self, control: Control) {
        let _ = self.controls.send(control);
    }
}

impl Drop for Capture {
    fn drop(&mut self) {
        self.stop.take();
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

struct Recorder {
    settings: Settings,
    ready: Ready,
    output: Sink,
    controls: mpsc::UnboundedReceiver<Control>,
}

impl Recorder {
    async fn screen(&mut self, memory: &Path, wanted: &str) -> Result<()> {
        if let Some(pictures) = extra::pictures(wanted) {
            return self.extra(wanted, pictures).await;
        }
        let monitors = core_input::outputs()?;
        let session = portal::Session::open(memory, wanted, &monitors).await?;
        let token = session.token.as_deref();
        let names = session.streams.iter().map(|s| s.display.as_deref());
        let names: Vec<_> = names.map(|name| name.unwrap_or(wanted)).collect();
        if let Some(token) = token {
            Memory::keep(memory, token, &names);
        }
        match session
            .streams
            .iter()
            .find(|s| s.display.as_deref().is_none_or(|d| d == wanted))
        {
            Some(stream) => {
                let source = format!(
                    "pipewiresrc fd={} path={} do-timestamp=true",
                    session.pipewire.as_raw_fd(),
                    stream.node,
                );
                let unsure = stream.display.is_none();
                let check = Check {
                    memory,
                    token,
                    monitors: &monitors,
                    wanted,
                };
                let recorded = async {
                    let source = Source::start(&source)?;
                    let result = self.record(&source, unsure.then_some(check)).await;
                    // It also fails when the owner stops it, and then that is the reason to give.
                    sleep(Duration::from_millis(500)).await;
                    result
                };
                tokio::select! {
                    result = recorded => result,
                    result = session.closed() => result,
                }
            }
            None => {
                self.others(&monitors, &names);
                session.closed().await
            }
        }
    }

    /// Goes on when its size changes.
    async fn extra(
        &mut self,
        wanted: &str,
        mut pictures: watch::Receiver<Arc<Source>>,
    ) -> Result<()> {
        loop {
            let now = pictures.borrow_and_update().clone();
            let result = tokio::select! {
                changed = pictures.changed() => {
                    changed.context("the extra display is gone")?;
                    continue;
                }
                result = self.record(&now, None) => result,
            };
            // The pictures end a little before the new ones come.
            if let Ok(Ok(())) = timeout(Duration::from_secs(3), pictures.changed()).await {
                continue;
            }
            // Its owner can take it away in the desktop's own way.
            ensure!(extra::current(wanted).is_some(), End::Stopped);
            return result;
        }
    }

    /// Tells the viewer which displays there are instead of the one it wanted.
    fn others(&mut self, monitors: &[Monitor], names: &[&str]) {
        let monitors = monitors.iter().filter(|m| names.contains(&&m.name[..]));
        let displays = monitors.enumerate().map(|(i, m)| display(m, i == 0));
        (self.output)(Ok(Output::Displays(displays.collect())));
    }

    async fn record(&mut self, source: &Source, mut check: Option<Check<'_>>) -> Result<()> {
        let mut shots = source.shots.clone();
        // One that is there already counts.
        shots.mark_changed();
        let mut last: Option<gst::Sample> = None;
        let mut waiting = false;
        let mut encoder: Option<Encoder> = None;
        let mut pacer = plan::Pacer::new(self.settings.fps);
        let begun = Instant::now();
        let mut patience = pin!(sleep(Duration::from_secs(10)));
        loop {
            let busy = encoder.as_ref().is_some_and(Encoder::is_full);
            let pause = if busy {
                Encoder::PATIENCE
            } else {
                Duration::from_millis(2)
            };
            let due = pacer.wait(begun.elapsed());
            tokio::select! {
                error = source.pipeline.failure() => return Err(error),
                // A still screen may send nothing yet, but it agrees on a format.
                () = &mut patience, if !source.is_connected() => {
                    ensure!(source.is_connected(), "PipeWire sends no picture; is its session manager running?");
                }
                changed = shots.changed() => {
                    changed.context("the desktop stopped sending pictures")?;
                    last.clone_from(&shots.borrow_and_update());
                    waiting = last.is_some();
                }
                Some(control) = self.controls.recv() => match control {
                    Control::Bitrate(bits) => {
                        self.settings.bits_per_second = bits;
                        if let Some(encoder) = &encoder {
                            encoder.set_bitrate(bits);
                        }
                    }
                    Control::Keyframe => {
                        if let Some(encoder) = &encoder {
                            encoder.request_keyframe();
                        }
                        waiting = last.is_some();
                    }
                },
                frame = next_frame(&mut encoder) => (self.output)(Ok(Output::Frame(frame?))),
                // There is nothing to wait on until `ready` changes its mind.
                () = sleep(due.max(pause)), if waiting => {}
            }
            let now = begun.elapsed();
            let full = encoder.as_ref().is_some_and(Encoder::is_full);
            if !waiting || full || !pacer.wait(now).is_zero() || !(self.ready)() {
                continue;
            }
            let Some(shot) = &last else {
                continue;
            };
            let caps = shot.caps().context("a picture without a format")?;
            let info = VideoInfo::from_caps(caps)?;
            if let Some(check) = check.take() {
                let name = check.which(info.width(), info.height());
                if name != check.wanted {
                    if let Some(token) = check.token {
                        Memory::keep(check.memory, token, &[name]);
                    }
                    self.others(check.monitors, &[name]);
                    std::future::pending::<()>().await;
                }
            }
            if encoder.as_ref().is_none_or(|e| e.input != info) {
                // Two at once may be more than the graphics chip allows.
                drop(encoder.take());
                encoder = Some(Encoder::open(&info, self.settings).await?);
            }
            if let Some(encoder) = &mut encoder {
                encoder.push(shot.buffer().context("no picture")?, now)?;
                pacer.sent(now);
                waiting = false;
            }
        }
    }
}

/// For a display the desktop does not name: only its size tells which it is.
struct Check<'a> {
    memory: &'a Path,
    token: Option<&'a str>,
    monitors: &'a [Monitor],
    wanted: &'a str,
}

impl<'a> Check<'a> {
    // shortcut: with two displays of one size this cannot see that the owner chose the other one,
    // and clicks land on the wrong one; compare the pictures when somebody has that on Hyprland.
    fn which(&self, width: u32, height: u32) -> &'a str {
        let same = |m: &&Monitor| m.pixels == (width as i32, height as i32);
        let names = || self.monitors.iter().filter(same).map(|m| &m.name[..]);
        match names().any(|name| name == self.wanted) {
            true => self.wanted,
            false => names().next().unwrap_or(self.wanted),
        }
    }
}

pub struct Source {
    pipeline: Pipeline,
    sink: AppSink,
    /// The newest picture.
    shots: watch::Receiver<Option<gst::Sample>>,
}

impl Source {
    /// Of a PipeWire node, in this size if it gives any.
    fn of_node(node: u32, size: Option<Mode>) -> Result<Self> {
        gst::init().context("GStreamer does not work here")?;
        let mut source = format!("pipewiresrc path={node} do-timestamp=true");
        if let Some(Mode { width, height, hz }) = size {
            source += &format!(" ! video/x-raw,width={width},height={height},max-framerate={hz}/1");
        }
        Self::start(&source)
    }

    /// Before another one takes the pictures of the same node.
    fn stop(&self) {
        self.pipeline.stop();
    }

    fn start(source: &str) -> Result<Self> {
        let pipeline = Pipeline::new(&format!(
            "{source} ! appsink name=out sync=false max-buffers=1 drop=true"
        ))?;
        let (sender, shots) = watch::channel(None);
        let new_sample = move |sink: &AppSink| {
            let sample = sink.pull_sample().map_err(|_| gst::FlowError::Eos)?;
            // The desktop has few of these and waits for them, but the last one may be needed for
            // a keyframe much later.
            let own = sample.buffer().map(|b| b.copy_deep());
            // It also sends empty ones, for news about the cursor.
            if let (Some(Ok(own)), Some(caps)) = (own, sample.caps())
                && VideoInfo::from_caps(caps).is_ok_and(|info| own.size() >= info.size())
            {
                let caps = caps.to_owned();
                let sample = gst::Sample::builder().buffer(&own).caps(&caps);
                sender.send_replace(Some(sample.build()));
            }
            Ok(gst::FlowSuccess::Ok)
        };
        let sink: AppSink = pipeline.element("out")?;
        let formats = ["BGRx", "BGRA", "RGBx", "RGBA"];
        let caps = gst::Caps::builder("video/x-raw").field("format", gst::List::new(formats));
        sink.set_caps(Some(&caps.build()));
        sink.set_callbacks(AppSinkCallbacks::builder().new_sample(new_sample).build());
        pipeline.play()?;
        Ok(Self {
            pipeline,
            sink,
            shots,
        })
    }

    fn is_connected(&self) -> bool {
        self.sink
            .static_pad("sink")
            .is_some_and(|pad| pad.has_current_caps())
    }
}

async fn next_frame(encoder: &mut Option<Encoder>) -> Result<Frame> {
    match encoder {
        Some(encoder) => encoder.next().await,
        None => std::future::pending().await,
    }
}
