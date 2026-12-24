use super::nal::unit;
use super::plan::fit;
use crate::{Frame, Settings};
use anyhow::{Context, Error, Result, anyhow};
use gstreamer as gst;
use gstreamer::glib;
use gstreamer::prelude::*;
use gstreamer_app::{AppSink, AppSinkCallbacks, AppSrc};
use gstreamer_video::{UpstreamForceKeyUnitEvent, VideoInfo};
use std::time::{Duration, Instant};
use tokio::sync::{mpsc, watch};
use tokio::time::timeout;

struct Candidate {
    element: &'static str,
    hevc: bool,
    /// Scales, and turns RGB into YUV.
    convert: &'static str,
    /// Bits in one unit of its `bitrate`.
    unit: u32,
    /// What this version of the element does not have is left out.
    settings: &'static [(&'static str, &'static str)],
}

/// Left to themselves some encoders ask for more colour than decoders in hardware have.
const CPU: &str = "videoconvertscale n-threads=4 ! video/x-raw,format=(string){NV12,I420}";
const VA: &str = "vapostproc ! video/x-raw(memory:VAMemory)";
const VA_SETTINGS: &[(&str, &str)] = &[
    ("rate-control", "cbr"),
    ("b-frames", "0"),
    ("ref-frames", "1"),
    ("key-int-max", "1024"),
    ("target-usage", "6"),
];

const NV_SETTINGS: &[(&str, &str)] = &[
    ("preset", "p3"),
    ("tune", "ultra-low-latency"),
    ("rc-mode", "cbr"),
    ("zerolatency", "true"),
    ("bframes", "0"),
    ("gop-size", "-1"),
];

/// The best first. Set so that no frame waits inside, and keyframes come (almost) only on request.
/// Those for HEVC need a graphics chip that has it.
const CANDIDATES: &[Candidate] = &[
    Candidate {
        element: "vah265enc",
        hevc: true,
        convert: VA,
        unit: 1000,
        settings: VA_SETTINGS,
    },
    Candidate {
        element: "vah265lpenc",
        hevc: true,
        convert: VA,
        unit: 1000,
        settings: VA_SETTINGS,
    },
    Candidate {
        element: "nvh265enc",
        hevc: true,
        convert: CPU,
        unit: 1000,
        settings: NV_SETTINGS,
    },
    Candidate {
        element: "vah264enc",
        hevc: false,
        convert: VA,
        unit: 1000,
        settings: VA_SETTINGS,
    },
    // All that newer Intel chips have.
    Candidate {
        element: "vah264lpenc",
        hevc: false,
        convert: VA,
        unit: 1000,
        settings: VA_SETTINGS,
    },
    Candidate {
        element: "nvh264enc",
        hevc: false,
        convert: CPU,
        unit: 1000,
        settings: NV_SETTINGS,
    },
    Candidate {
        element: "openh264enc",
        hevc: false,
        convert: CPU,
        unit: 1,
        settings: &[
            // Its mode for screens makes every frame of a moving picture a keyframe.
            ("usage-type", "camera"),
            ("scene-change-detection", "false"),
            ("rate-control", "bitrate"),
            ("complexity", "low"),
            ("gop-size", "0"),
            ("slice-mode", "auto"),
        ],
    },
    // GPL, so only ever loaded when the owner installed it, and never needed.
    Candidate {
        element: "x264enc",
        hevc: false,
        convert: CPU,
        unit: 1000,
        settings: &[
            ("tune", "zerolatency"),
            ("speed-preset", "superfast"),
            ("bframes", "0"),
            ("key-int-max", "2147483647"),
        ],
    },
];

/// By their names in GStreamer.
pub fn elements() -> impl Iterator<Item = &'static str> {
    CANDIDATES.iter().map(|candidate| candidate.element)
}

/// Stops when dropped.
pub struct Pipeline {
    pipeline: gst::Pipeline,
    failed: watch::Receiver<Option<String>>,
}

impl Pipeline {
    pub fn new(description: &str) -> Result<Self> {
        let pipeline = gst::parse::launch(description).context("GStreamer lacks a plugin")?;
        let pipeline = pipeline.downcast::<gst::Pipeline>();
        let pipeline = pipeline.map_err(|_| anyhow!("not a pipeline"))?;
        let (fail, failed) = watch::channel(None);
        let bus = pipeline.bus().context("no bus")?;
        bus.set_sync_handler(move |_, message| {
            let news = match message.view() {
                gst::MessageView::Error(error) => Some(error.error().to_string()),
                gst::MessageView::Eos(_) => Some("no more pictures".into()),
                _ => None,
            };
            if news.is_some() {
                // The first one is the cause of the others.
                fail.send_if_modified(|old| {
                    old.is_none() && {
                        *old = news;
                        true
                    }
                });
            }
            gst::BusSyncReply::Drop
        });
        Ok(Self { pipeline, failed })
    }

    pub fn element<T: IsA<gst::Element>>(&self, name: &str) -> Result<T> {
        let element = self.pipeline.by_name(name).context("no such element")?;
        element
            .downcast()
            .map_err(|_| anyhow!("another kind of element"))
    }

    pub fn play(&self) -> Result<()> {
        let playing = self.pipeline.set_state(gst::State::Playing);
        // The bus knows more than "failed to change state".
        match self.failed.borrow().clone() {
            Some(cause) => Err(Error::msg(cause)),
            None => playing.map(drop).context("GStreamer does not start"),
        }
    }

    /// Why it stopped, if it did.
    pub fn has_failed(&self) -> Option<Error> {
        let cause = self.failed.borrow().clone();
        cause.map(|cause| anyhow!("GStreamer: {cause}"))
    }

    pub fn stop(&self) {
        let _ = self.pipeline.set_state(gst::State::Null);
    }

    pub async fn failure(&self) -> Error {
        let mut failed = self.failed.clone();
        let cause = failed.wait_for(Option::is_some).await;
        let cause = cause.ok().and_then(|cause| cause.clone());
        anyhow!("GStreamer: {}", cause.unwrap_or_default())
    }
}

impl Drop for Pipeline {
    fn drop(&mut self) {
        self.stop();
    }
}

/// Encodes one frame at a time.
pub struct Encoder {
    pub input: VideoInfo,
    size: (u32, u32),
    pipeline: Pipeline,
    source: AppSrc,
    element: gst::Element,
    unit: u32,
    hevc: bool,
    encoded: mpsc::UnboundedReceiver<Vec<u8>>,
    sets: Vec<Vec<u8>>,
    /// When the frame inside went in, and its time.
    inside: Option<(Instant, Duration)>,
}

impl Encoder {
    /// Longer than this, and the encoder has swallowed the frame.
    pub const PATIENCE: Duration = Duration::from_millis(500);

    /// The first that really encodes: a plugin can be there without a device that works.
    pub async fn open(input: &VideoInfo, settings: Settings) -> Result<Self> {
        let mut last = None;
        for candidate in CANDIDATES.iter().filter(|c| settings.hevc || !c.hevc) {
            if gst::ElementFactory::find(candidate.element).is_none() {
                continue;
            }
            match Self::try_open(candidate, input, settings).await {
                Ok(encoder) => return Ok(encoder),
                Err(error) => last = Some(error.context(candidate.element)),
            }
        }
        Err(last.unwrap_or_else(|| {
            anyhow!("GStreamer has no H.264 encoder here; install its OpenH264 or VA plugin")
        }))
    }

    async fn try_open(
        candidate: &Candidate,
        input: &VideoInfo,
        settings: Settings,
    ) -> Result<Self> {
        let size = fit(input.width(), input.height(), settings.max_size);
        // The VA ones pad by themselves.
        let missing = |side: u32| side.next_multiple_of(16) - side;
        let pad = match (missing(size.0), missing(size.1)) {
            (0, 0) => String::new(),
            (x, y) if candidate.hevc && candidate.convert == CPU => {
                // It forgets the colorimetry, and changes the colours to match.
                format!(
                    "! videobox right=-{x} bottom=-{y} ! video/x-raw,colorimetry=bt709 \
                     ! videoconvert"
                )
            }
            _ => String::new(),
        };
        let codec = if candidate.hevc { "h265" } else { "h264" };
        let pipeline = Pipeline::new(&format!(
            "appsrc name=in is-live=true format=time ! {},width={},height={},\
             pixel-aspect-ratio=1/1,colorimetry=bt709 {pad} ! {} name=enc \
             ! video/x-{codec},stream-format=byte-stream,alignment=au ! appsink name=out sync=false",
            candidate.convert, size.0, size.1, candidate.element,
        ))?;
        let element: gst::Element = pipeline.element("enc")?;
        for (name, value) in candidate.settings {
            if let Some(property) = element.find_property(name)
                && let Ok(value) = glib::Value::deserialize(value, property.value_type())
            {
                element.set_property_from_value(name, &value);
            }
        }
        let source: AppSrc = pipeline.element("in")?;
        // The desktop leaves the rate open, and encoders share out the bits by it.
        let caps = VideoInfo::builder(input.format(), input.width(), input.height())
            .fps(gst::Fraction::new(settings.fps as i32, 1))
            .colorimetry(&input.colorimetry())
            .build()?;
        source.set_caps(Some(&caps.to_caps()?));
        let (sender, encoded) = mpsc::unbounded_channel();
        let new_sample = move |sink: &AppSink| {
            let sample = sink.pull_sample().map_err(|_| gst::FlowError::Eos)?;
            if let Some(Ok(data)) = sample.buffer().map(|b| b.map_readable()) {
                let _ = sender.send(data.to_vec());
            }
            Ok(gst::FlowSuccess::Ok)
        };
        let sink: AppSink = pipeline.element("out")?;
        sink.set_callbacks(AppSinkCallbacks::builder().new_sample(new_sample).build());
        let mut encoder = Self {
            input: input.clone(),
            size,
            pipeline,
            source,
            element,
            unit: candidate.unit,
            hevc: candidate.hevc,
            encoded,
            sets: Vec::new(),
            inside: None,
        };
        encoder.set_bitrate(settings.bits_per_second);
        encoder.pipeline.play()?;
        let blank = gst::Buffer::with_size(input.size())?;
        encoder.push(&blank, Duration::ZERO)?;
        let tried = timeout(Duration::from_secs(3), encoder.next()).await;
        tried.context("nothing came out")??;
        encoder.request_keyframe();
        Ok(encoder)
    }

    pub fn is_full(&self) -> bool {
        self.inside
            .is_some_and(|(since, _)| since.elapsed() < Self::PATIENCE)
    }

    /// `at` has to grow from one to the next.
    pub fn push(&mut self, picture: &gst::BufferRef, at: Duration) -> Result<()> {
        let mut picture = picture.copy();
        let changed = picture.make_mut();
        changed.set_pts(gst::ClockTime::from_nseconds(at.as_nanos() as u64));
        changed.set_dts(None);
        self.source.push_buffer(picture)?;
        self.inside = Some((Instant::now(), at));
        Ok(())
    }

    /// Waits forever while nothing is inside. Safe to cancel.
    pub async fn next(&mut self) -> Result<Frame> {
        loop {
            let data = tokio::select! {
                Some(data) = self.encoded.recv() => data,
                error = self.pipeline.failure() => return Err(error),
            };
            let Some((_, at)) = self.inside.take() else {
                continue;
            };
            if let Some((data, keyframe)) = unit(&data, &mut self.sets, self.hevc) {
                return Ok(Frame {
                    keyframe,
                    hevc: self.hevc,
                    time: at.as_micros() as u64,
                    width: self.size.0 as u16,
                    height: self.size.1 as u16,
                    data: data.into(),
                });
            }
        }
    }

    pub fn request_keyframe(&self) {
        let event = UpstreamForceKeyUnitEvent::builder().all_headers(true);
        self.element.send_event(event.build());
    }

    pub fn set_bitrate(&self, bits: u32) {
        let bits = crate::bits(bits, self.hevc);
        self.element.set_property("bitrate", bits / self.unit);
    }
}
