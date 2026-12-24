//! H.264 and HEVC through GStreamer, to pixels in main memory that Flutter can show.
use crate::Frame;
use crate::texture::Picture;
use anyhow::{Context, Result, anyhow, ensure};
use gstreamer as gst;
use gstreamer::prelude::*;
use gstreamer_app::AppSink;
use gstreamer_video::video_frame::Readable;
use gstreamer_video::{VideoFormat, VideoFrame, VideoFrameExt, VideoInfo};

/// The best first. None of them may keep a frame to itself: each has to come out before the next
/// one goes in.
const CHOICES: [&str; 5] = [
    "vah264dec ! vapostproc",
    "vah264dec ! videoconvert n-threads=4",
    "nvh264dec ! videoconvert n-threads=4",
    // Several threads on one frame, not one each, which would hold frames back.
    "avdec_h264 thread-type=slice output-corrupt=false ! videoconvert n-threads=4",
    // shortcut: always one frame behind unless the stream is baseline, so it comes last; drop it
    // when gst-libav can be counted on.
    "openh264dec ! videoconvert n-threads=4",
];

/// For HEVC only what a graphics chip does.
const HEVC_CHOICES: [&str; 3] = [
    "vah265dec ! vapostproc",
    "vah265dec ! videoconvert n-threads=4",
    "nvh265dec ! videoconvert n-threads=4",
];

pub fn hevc_decoder(_by_hardware: bool) -> bool {
    // The plugins only have those that the driver has.
    let there = |name: &str| gst::ElementFactory::find(name).is_some();
    gst::init().is_ok() && (there("vah265dec") || there("nvh265dec"))
}

/// The decoders by their names in GStreamer.
pub fn elements() -> impl Iterator<Item = &'static str> {
    CHOICES
        .iter()
        .filter_map(|choice| choice.split_whitespace().next())
}

/// RGBA without gaps between the rows.
pub enum Surface {
    Mapped(Box<VideoFrame<Readable>>),
    Copied(Vec<u8>, u32, u32),
}

impl Surface {
    fn new(sample: &gst::Sample) -> Result<Self> {
        let info = VideoInfo::from_caps(sample.caps().context("no caps")?)?;
        ensure!(info.format() == VideoFormat::Rgba, "another format");
        let buffer = sample.buffer_owned().context("no buffer")?;
        let frame = VideoFrame::from_buffer_readable(buffer, &info)
            .map_err(|_| anyhow!("a picture that cannot be read"))?;
        let (width, height) = (frame.width(), frame.height());
        let (row, stride) = (width as usize * 4, frame.plane_stride()[0] as usize);
        if stride == row {
            return Ok(Self::Mapped(frame.into()));
        }
        let rows = frame.plane_data(0)?.chunks(stride).take(height as usize);
        let pixels: Vec<u8> = rows.flat_map(|line| &line[..row]).copied().collect();
        ensure!(pixels.len() == row * height as usize, "short picture");
        Ok(Self::Copied(pixels, width, height))
    }

    /// The same pixels for another pipeline, without a time.
    pub fn buffer(&self) -> gst::Buffer {
        match self {
            Self::Mapped(frame) => {
                let mut same = gst::Buffer::new();
                let copied = gst::BufferCopyFlags::MEMORY;
                let whole = frame.buffer().copy_into(same.make_mut(), copied, ..);
                whole.map(|()| same).unwrap_or_default()
            }
            Self::Copied(data, ..) => gst::Buffer::from_slice(data.clone()),
        }
    }

    pub fn picture(&self) -> Picture {
        let (data, width, height) = match self {
            Self::Mapped(frame) => (
                frame.plane_data(0).map_or(&[][..], |data| data),
                frame.width(),
                frame.height(),
            ),
            Self::Copied(data, width, height) => (&data[..], *width, *height),
        };
        Picture {
            data: data.as_ptr().cast(),
            width,
            height,
        }
    }
}

/// One way to decode, for as long as nothing goes wrong. A frame goes through all of it on the
/// thread that brings it.
pub struct Session {
    pipeline: gst::Pipeline,
    input: gst::Pad,
    output: AppSink,
}

impl Session {
    pub const HELP: &str = "No video decoder works on this PC. GStreamer has them in the packages \
         gst-plugin-va, gst-plugins-bad and gst-libav";

    pub fn choices(hevc: bool) -> usize {
        if hevc {
            HEVC_CHOICES.len()
        } else {
            CHOICES.len()
        }
    }

    pub fn start(choice: usize, _: i64, hevc: bool) -> Result<Self> {
        gst::init().context("GStreamer does not work here")?;
        let (codec, decoder) = match hevc {
            true => ("h265", HEVC_CHOICES[choice]),
            false => ("h264", CHOICES[choice]),
        };
        let description = format!(
            "{codec}parse name=in ! {decoder} ! video/x-raw,format=RGBA \
             ! appsink name=out sync=false async=false max-buffers=1 drop=true enable-last-sample=false"
        );
        let pipeline = gst::parse::launch(&description)?
            .downcast::<gst::Pipeline>()
            .map_err(|_| anyhow!("not a pipeline"))?;
        let parser = pipeline.by_name("in").context("no parser")?;
        let output = pipeline.by_name("out").context("no output")?;
        let output = output.downcast().map_err(|_| anyhow!("no output"))?;
        // Decoders hold frames back unless the source says that it is live.
        let input = gst::Pad::builder(gst::PadDirection::Src)
            .query_function(|pad, parent, query| match query.view_mut() {
                gst::QueryViewMut::Latency(latency) => {
                    latency.set(true, gst::ClockTime::ZERO, None);
                    true
                }
                _ => gst::Pad::query_default(pad, parent, query),
            })
            .build();
        // From here on, dropping it stops the pipeline.
        let session = Self {
            pipeline,
            input,
            output,
        };
        session
            .input
            .link(&parser.static_pad("sink").context("no parser pad")?)?;
        session.pipeline.set_state(gst::State::Playing)?;
        session.input.set_active(true)?;
        let caps = gst::Caps::builder(format!("video/x-{codec}"))
            .field("stream-format", "byte-stream")
            // For a sender that does not write it into the stream.
            .field("colorimetry", "bt709")
            .field("alignment", "au")
            .build();
        for event in [
            gst::event::StreamStart::new("screen"),
            gst::event::Caps::new(&caps),
            gst::event::Segment::new(&gst::FormattedSegment::<gst::ClockTime>::new()),
        ] {
            session.input.push_event(event);
        }
        Ok(session)
    }

    pub fn decode(&mut self, frame: &Frame) -> Result<Option<Surface>> {
        let mut buffer = gst::Buffer::from_slice(frame.data.clone());
        // Only the order matters, and what comes from the network is not to be trusted.
        let time = self.pipeline.current_running_time();
        buffer.get_mut().context("shared")?.set_pts(time);
        self.input.push(buffer).context("decoder")?;
        let sample = self.output.try_pull_sample(gst::ClockTime::ZERO);
        sample.as_ref().map(Surface::new).transpose()
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        let _ = self.input.set_active(false);
        let _ = self.pipeline.set_state(gst::State::Null);
    }
}
