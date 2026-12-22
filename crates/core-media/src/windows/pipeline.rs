//! From an image of the desktop to encoded frames, all on the GPU.
use super::encode::{Config, Encoder, MAX_HELD, Notes};
use super::gpu::{Convert, Gpu, Scaler, ToneMap};
use super::mft;
use super::plan::fit;
use crate::{Frame, Settings};
use anyhow::{Context, Result};
use std::time::{Duration, Instant};
use windows::Win32::Graphics::Direct3D11::*;
use windows::Win32::Graphics::Dxgi::Common::*;

/// Everything that needs a new pipeline when it changes.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Layout {
    /// Before rotation.
    pub size: (u32, u32),
    pub format: DXGI_FORMAT,
    /// Clockwise, from the image to what the user sees.
    pub quarter_turns: i32,
    /// Linear value of white in an HDR desktop, 1.0 is 80 nits.
    pub white: f32,
}

/// Which encoders failed, so that the next pipeline does not try them again.
#[derive(Default)]
pub struct Choice {
    pub skip: usize,
    pub notes: Notes,
}

pub struct Pipeline {
    pub layout: Layout,
    /// The desktop goes here.
    pub image: ID3D11Texture2D,
    pub encoder: Encoder,
    config: Config,
    gpu: Gpu,
    tone_map: Option<ToneMap>,
    scaler: Scaler,
    input: ID3D11VideoProcessorInputView,
    /// One more than an encoder may hold, so none is overwritten while it is read.
    ring: Vec<(ID3D11Texture2D, ID3D11VideoProcessorOutputView)>,
    next: usize,
}

impl Pipeline {
    pub fn new(gpu: &Gpu, layout: Layout, settings: Settings, choice: &mut Choice) -> Result<Self> {
        let none = D3D11_RESOURCE_MISC_FLAG(0);
        let (width, height) = layout.size;
        let upright = if layout.quarter_turns % 2 == 0 {
            (width, height)
        } else {
            (height, width)
        };
        let size = fit(upright.0, upright.1, settings.max_size);
        let image = gpu.texture(layout.size, layout.format, none)?;
        let scaler = Scaler::new(
            gpu,
            Convert::RgbToYuv,
            layout.size,
            size,
            layout.quarter_turns,
        )?;
        // Windows also composes in this format for some wide gamut displays.
        let (tone_map, input) = if layout.format == DXGI_FORMAT_R16G16B16A16_FLOAT {
            let sdr = gpu.texture(layout.size, DXGI_FORMAT_B8G8R8A8_UNORM, none)?;
            let tone_map = ToneMap::new(gpu, &image, &sdr, layout.white).context("HDR")?;
            (Some(tone_map), scaler.input(&sdr)?)
        } else {
            (None, scaler.input(&image)?)
        };
        let ring = (0..=MAX_HELD)
            .map(|_| {
                let texture = gpu.texture(size, DXGI_FORMAT_NV12, none)?;
                let view = scaler.output(&texture)?;
                Ok((texture, view))
            })
            .collect::<Result<_>>()?;
        let config = Config {
            size,
            fps: settings.fps,
            bits_per_second: settings.bits_per_second,
        };
        let (encoder, index) = Encoder::open(gpu, config, choice.skip, &mut choice.notes)?;
        choice.skip = index;
        Ok(Self {
            layout,
            image,
            encoder,
            config,
            gpu: gpu.clone(),
            tone_map,
            scaler,
            input,
            ring,
            next: 0,
        })
    }

    pub fn set_bitrate(&mut self, bits_per_second: u32) -> Result<()> {
        self.config.bits_per_second = bits_per_second;
        self.encoder.set_bitrate(bits_per_second)
    }

    /// Encodes `image`. Returns how long the conversion and the encoder took. The first is only the
    /// time to hand it to the GPU; the encoder waits for the rest.
    pub fn encode(
        &mut self,
        time: u64,
        keyframe: bool,
        choice: &mut Choice,
        output: &mut dyn FnMut(Frame),
    ) -> Result<(Duration, Duration)> {
        let start = Instant::now();
        if let Some(tone_map) = &self.tone_map {
            tone_map.run(&self.gpu);
        }
        let (texture, view) = &self.ring[self.next];
        self.next = (self.next + 1) % self.ring.len();
        self.scaler.run(&self.input, view)?;
        unsafe { self.gpu.context.Flush() };
        let converted = Instant::now();
        while let Err(e) = mft::surface(texture)
            .and_then(|picture| self.encoder.encode(&picture, time, keyframe, output))
        {
            // Then no encoder can work, and everything has to be made again.
            unsafe { self.gpu.device.GetDeviceRemovedReason() }.context("GPU reset")?;
            // shortcut: a passing fault gives up this encoder until the capture starts again, retry
            // it when that shows up in practice.
            choice.notes.add(format!("{}: {e:#}", self.encoder.name));
            choice.skip += 1;
            let (encoder, index) =
                Encoder::open(&self.gpu, self.config, choice.skip, &mut choice.notes)?;
            choice.skip = index;
            self.encoder = encoder;
        }
        Ok((converted - start, converted.elapsed()))
    }
}
