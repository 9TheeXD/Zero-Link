//! Sound through PulseAudio's protocol, which PipeWire speaks too. Both move a stream along when its
//! owner chooses another output.
use super::encode::Pipeline;
use crate::sound::{FRAME, Fill, Heard};
use anyhow::{Context, Result};
use gstreamer as gst;
use gstreamer::prelude::*;
use gstreamer_app::{AppSink, AppSinkCallbacks, AppSrc, AppSrcCallbacks};
use std::sync::{Arc, Mutex, PoisonError};
use tokio::task::JoinHandle;

const FORMAT: &str = "audio/x-raw,format=F32LE,rate=48000,channels=2,layout=interleaved";

/// Hears what this device plays until dropped.
pub struct Listener(JoinHandle<()>);

impl Listener {
    /// Has to be called inside a tokio runtime.
    pub fn start(heard: Heard) -> Result<Self> {
        gst::init().context("GStreamer does not work here")?;
        let pipeline = Pipeline::new(&format!(
            "pulsesrc client-name=\"Zero Link\" device=@DEFAULT_MONITOR@ buffer-time=100000 latency-time=10000 \
             ! {FORMAT} ! appsink name=out sync=false"
        ))?;
        let heard = Arc::new(Mutex::new(heard));
        let hear = move |samples: Result<&[f32]>| {
            heard.lock().unwrap_or_else(PoisonError::into_inner)(samples)
        };
        let failed = hear.clone();
        let new_sample = move |sink: &AppSink| {
            let sample = sink.pull_sample().map_err(|_| gst::FlowError::Eos)?;
            if let Some(data) = sample.buffer().and_then(|b| b.map_readable().ok()) {
                let samples = data.as_chunks().0.iter();
                let samples: Vec<_> = samples.map(|s| f32::from_le_bytes(*s)).collect();
                hear(Ok(&samples));
            }
            Ok(gst::FlowSuccess::Ok)
        };
        let sink: AppSink = pipeline.element("out")?;
        sink.set_callbacks(AppSinkCallbacks::builder().new_sample(new_sample).build());
        pipeline.play()?;
        Ok(Self(tokio::spawn(async move {
            let error = pipeline.failure().await;
            failed(Err(error));
        })))
    }
}

impl Drop for Listener {
    fn drop(&mut self) {
        self.0.abort();
    }
}

/// Plays until dropped. After a failure it asks for no more.
pub struct Speaker {
    _pipeline: Pipeline,
}

impl Speaker {
    pub fn start(fill: Fill) -> Result<Self> {
        Self::on(None, fill)
    }

    /// None is the default output.
    pub fn on(output: Option<&str>, mut fill: Fill) -> Result<Self> {
        gst::init().context("GStreamer does not work here")?;
        let pipeline = Pipeline::new(&format!(
            "appsrc name=in format=time caps={FORMAT} max-bytes={} \
             ! pulsesink name=out client-name=\"Zero Link\" sync=false buffer-time=40000 latency-time=10000",
            FRAME * size_of::<f32>()
        ))?;
        let need_data = move |source: &AppSrc, _| {
            let mut samples = [0.0; FRAME];
            fill(&mut samples);
            let data: Vec<_> = samples.iter().flat_map(|s| s.to_le_bytes()).collect();
            // Only refused while it stops.
            let _ = source.push_buffer(gst::Buffer::from_slice(data));
        };
        if let Some(output) = output {
            let sink: gst::Element = pipeline.element("out")?;
            sink.set_property("device", output);
        }
        let source: AppSrc = pipeline.element("in")?;
        source.set_callbacks(AppSrcCallbacks::builder().need_data(need_data).build());
        pipeline.play()?;
        Ok(Self {
            _pipeline: pipeline,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;
    use tokio::time::sleep;

    /// Needs a sound server, and says when there is none.
    #[tokio::test(flavor = "multi_thread")]
    async fn it_hears_what_plays_here() {
        let loudest = Arc::new(Mutex::new(0f32));
        let heard = loudest.clone();
        let heard: Heard = Box::new(move |samples| {
            let samples = samples.unwrap();
            let mut loudest = heard.lock().unwrap();
            *loudest = samples.iter().fold(*loudest, |a, b| a.max(b.abs()));
        });
        let listener = match Listener::start(heard) {
            Ok(listener) => listener,
            Err(error) => return eprintln!("skipped: {error:#}"),
        };
        let mut time = 0;
        let tone: Fill = Box::new(move |out| {
            for both in out.as_chunks_mut::<2>().0 {
                both.fill((time as f32 * 0.06).sin() / 2.0);
                time += 1;
            }
        });
        let speaker = Speaker::start(tone).unwrap();
        for _ in 0..100 {
            sleep(Duration::from_millis(50)).await;
            if *loudest.lock().unwrap() > 0.4 {
                break;
            }
        }
        assert!(*loudest.lock().unwrap() > 0.4);
        drop(speaker);
        sleep(Duration::from_millis(300)).await;
        *loudest.lock().unwrap() = 0.0;
        sleep(Duration::from_millis(300)).await;
        assert!(*loudest.lock().unwrap() < 0.01);
        drop(listener);
    }
}
