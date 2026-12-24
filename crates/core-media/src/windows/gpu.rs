//! The Direct3D 11 device and the two passes that run on it.
use anyhow::{Context, Result, bail};
use std::mem::ManuallyDrop;
use windows::Win32::Foundation::{HMODULE, LUID, RECT};
use windows::Win32::Graphics::Direct3D::Fxc::D3DCompile;
use windows::Win32::Graphics::Direct3D::*;
use windows::Win32::Graphics::Direct3D11::*;
use windows::Win32::Graphics::Dxgi::Common::*;
use windows::Win32::Graphics::Dxgi::{
    CreateDXGIFactory1, IDXGIAdapter, IDXGIDevice, IDXGIFactory4,
};
use windows::core::{Interface, PCSTR, s};

#[derive(Clone)]
pub struct Gpu {
    pub device: ID3D11Device,
    pub context: ID3D11DeviceContext,
}

impl Gpu {
    pub fn on(adapter: &IDXGIAdapter, video: bool) -> Result<Self> {
        Self::create(Some(adapter), D3D_DRIVER_TYPE_UNKNOWN, video)
    }

    /// `adapter` is the LUID of the GPU that Flutter draws with, or 0 for the default one. A shared
    /// texture only opens on the same GPU.
    pub fn of_flutter(adapter: i64, video: bool) -> Result<Self> {
        if adapter == 0 {
            return Self::create(None, D3D_DRIVER_TYPE_HARDWARE, video);
        }
        let luid = LUID {
            LowPart: adapter as u32,
            HighPart: (adapter >> 32) as i32,
        };
        let adapter: IDXGIAdapter = unsafe {
            CreateDXGIFactory1::<IDXGIFactory4>()?
                .EnumAdapterByLuid(luid)
                .context("the GPU is gone")?
        };
        Self::create(Some(&adapter), D3D_DRIVER_TYPE_UNKNOWN, video)
    }

    #[cfg(test)]
    pub fn default() -> Result<Self> {
        Self::of_flutter(0, true)
    }

    /// Software rendering, for tests: it has shaders but no video device.
    #[cfg(test)]
    pub fn warp() -> Result<Self> {
        Self::create(None, D3D_DRIVER_TYPE_WARP, false)
    }

    fn create(
        adapter: Option<&IDXGIAdapter>,
        driver: D3D_DRIVER_TYPE,
        video: bool,
    ) -> Result<Self> {
        let (mut device, mut context) = (None, None);
        let mut flags = D3D11_CREATE_DEVICE_BGRA_SUPPORT;
        if video {
            flags |= D3D11_CREATE_DEVICE_VIDEO_SUPPORT;
        }
        unsafe {
            D3D11CreateDevice(
                adapter,
                driver,
                HMODULE::default(),
                flags,
                None,
                D3D11_SDK_VERSION,
                Some(&mut device),
                None,
                Some(&mut context),
            )
        }
        .context(if video {
            "no Direct3D 11 device with video support"
        } else {
            "no Direct3D 11 device"
        })?;
        let device: ID3D11Device = device.context("no device")?;
        let context: ID3D11DeviceContext = context.context("no device context")?;
        // The encoder and decoder use the same device from their own threads.
        let _ = unsafe {
            context
                .cast::<ID3D11Multithread>()?
                .SetMultithreadProtected(true)
        };
        // So that a game filling the GPU does not hold up its own stream. Without the privilege for
        // the highest priority the default one stays.
        let _ = unsafe { device.cast::<IDXGIDevice>()?.SetGPUThreadPriority(7) };
        Ok(Self { device, context })
    }

    pub fn texture(
        &self,
        (width, height): (u32, u32),
        format: DXGI_FORMAT,
        misc: D3D11_RESOURCE_MISC_FLAG,
    ) -> Result<ID3D11Texture2D> {
        // The video processor only reads and writes textures that can be render targets.
        let mut bind = D3D11_BIND_RENDER_TARGET;
        if format != DXGI_FORMAT_NV12 {
            bind |= D3D11_BIND_SHADER_RESOURCE;
        }
        let desc = D3D11_TEXTURE2D_DESC {
            Width: width,
            Height: height,
            MipLevels: 1,
            ArraySize: 1,
            Format: format,
            SampleDesc: DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            Usage: D3D11_USAGE_DEFAULT,
            BindFlags: bind.0 as u32,
            CPUAccessFlags: 0,
            MiscFlags: misc.0 as u32,
        };
        let mut texture = None;
        unsafe { self.device.CreateTexture2D(&desc, None, Some(&mut texture)) }
            .with_context(|| format!("texture {width}x{height}, format {}", format.0))?;
        texture.context("no texture")
    }
}

pub fn describe(texture: &ID3D11Texture2D) -> D3D11_TEXTURE2D_DESC {
    let mut desc = D3D11_TEXTURE2D_DESC::default();
    unsafe { texture.GetDesc(&mut desc) };
    desc
}

#[derive(Clone, Copy, PartialEq)]
pub enum Convert {
    RgbToYuv,
    YuvToRgb,
}

/// Colour conversion, scaling and rotation in one pass of the video processor.
pub struct Scaler {
    device: ID3D11VideoDevice,
    context: ID3D11VideoContext1,
    list: ID3D11VideoProcessorEnumerator,
    processor: ID3D11VideoProcessor,
}

impl Scaler {
    /// `quarter_turns` clockwise, applied to `from` to get the orientation of `to`.
    pub fn new(
        gpu: &Gpu,
        convert: Convert,
        from: (u32, u32),
        to: (u32, u32),
        quarter_turns: i32,
    ) -> Result<Self> {
        let device: ID3D11VideoDevice = gpu.device.cast().context("no video device")?;
        let context: ID3D11VideoContext1 = gpu.context.cast().context("no video context 1")?;
        let rate = DXGI_RATIONAL {
            Numerator: 60,
            Denominator: 1,
        };
        let content = D3D11_VIDEO_PROCESSOR_CONTENT_DESC {
            InputFrameFormat: D3D11_VIDEO_FRAME_FORMAT_PROGRESSIVE,
            InputFrameRate: rate,
            InputWidth: from.0,
            InputHeight: from.1,
            OutputFrameRate: rate,
            OutputWidth: to.0,
            OutputHeight: to.1,
            Usage: D3D11_VIDEO_USAGE_PLAYBACK_NORMAL,
        };
        let list = unsafe { device.CreateVideoProcessorEnumerator(&content) }
            .context("no video processor")?;
        let processor =
            unsafe { device.CreateVideoProcessor(&list, 0) }.context("video processor refused")?;

        let rgb = DXGI_COLOR_SPACE_RGB_FULL_G22_NONE_P709;
        let yuv = DXGI_COLOR_SPACE_YCBCR_STUDIO_G22_LEFT_P709;
        let (input, output) = match convert {
            Convert::RgbToYuv => (rgb, yuv),
            Convert::YuvToRgb => (yuv, rgb),
        };
        let area = |(right, bottom): (u32, u32)| RECT {
            left: 0,
            top: 0,
            right: right as i32,
            bottom: bottom as i32,
        };
        unsafe {
            context.VideoProcessorSetStreamColorSpace1(&processor, 0, input);
            context.VideoProcessorSetOutputColorSpace1(&processor, output);
            // Off, or drivers "improve" the picture: denoise, sharpen, change contrast.
            context.VideoProcessorSetStreamAutoProcessingMode(&processor, 0, false);
            context.VideoProcessorSetStreamFrameFormat(
                &processor,
                0,
                D3D11_VIDEO_FRAME_FORMAT_PROGRESSIVE,
            );
            context.VideoProcessorSetStreamSourceRect(&processor, 0, true, Some(&area(from)));
            context.VideoProcessorSetStreamDestRect(&processor, 0, true, Some(&area(to)));
            context.VideoProcessorSetOutputTargetRect(&processor, true, Some(&area(to)));
        }
        if quarter_turns != 0 {
            let mut caps = D3D11_VIDEO_PROCESSOR_CAPS::default();
            unsafe { list.GetVideoProcessorCaps(&mut caps) }?;
            if caps.FeatureCaps & D3D11_VIDEO_PROCESSOR_FEATURE_CAPS_ROTATION.0 as u32 == 0 {
                bail!("this GPU cannot rotate the image of a rotated display");
            }
            unsafe {
                context.VideoProcessorSetStreamRotation(
                    &processor,
                    0,
                    true,
                    D3D11_VIDEO_PROCESSOR_ROTATION(quarter_turns),
                );
            }
        }
        Ok(Self {
            device,
            context,
            list,
            processor,
        })
    }

    /// Black right of the picture and below it, up to this size.
    pub fn pad(&self, (width, height): (u32, u32)) {
        let area = RECT {
            right: width as i32,
            bottom: height as i32,
            ..Default::default()
        };
        unsafe {
            self.context
                .VideoProcessorSetOutputTargetRect(&self.processor, true, Some(&area));
        }
    }

    pub fn input(&self, texture: &ID3D11Texture2D) -> Result<ID3D11VideoProcessorInputView> {
        let desc = D3D11_VIDEO_PROCESSOR_INPUT_VIEW_DESC {
            FourCC: 0,
            ViewDimension: D3D11_VPIV_DIMENSION_TEXTURE2D,
            Anonymous: Default::default(),
        };
        let mut view = None;
        unsafe {
            self.device
                .CreateVideoProcessorInputView(texture, &self.list, &desc, Some(&mut view))
        }
        .context("video processor input")?;
        view.context("no input view")
    }

    pub fn output(&self, texture: &ID3D11Texture2D) -> Result<ID3D11VideoProcessorOutputView> {
        let desc = D3D11_VIDEO_PROCESSOR_OUTPUT_VIEW_DESC {
            ViewDimension: D3D11_VPOV_DIMENSION_TEXTURE2D,
            Anonymous: Default::default(),
        };
        let mut view = None;
        unsafe {
            self.device
                .CreateVideoProcessorOutputView(texture, &self.list, &desc, Some(&mut view))
        }
        .context("video processor output")?;
        view.context("no output view")
    }

    pub fn run(
        &self,
        input: &ID3D11VideoProcessorInputView,
        output: &ID3D11VideoProcessorOutputView,
    ) -> Result<()> {
        let mut stream = D3D11_VIDEO_PROCESSOR_STREAM {
            Enable: true.into(),
            pInputSurface: ManuallyDrop::new(Some(input.clone())),
            ..Default::default()
        };
        let result = unsafe {
            self.context.VideoProcessorBlt(
                &self.processor,
                output,
                0,
                std::slice::from_ref(&stream),
            )
        };
        unsafe { ManuallyDrop::drop(&mut stream.pInputSurface) };
        result.context("video processor")
    }
}

/// HDR desktops are linear light where 1.0 is 80 nits. This brings normal windows back to what they
/// are without HDR. Only the brightest fifth gives a little room to the highlights above white, up
/// to `peak` times as bright, which keep their colour.
///
/// The result is what every viewer gets: Flutter 3.50 has no textures with more than 8 bits, nor a
/// way to tell a display that one is HDR, so HDR all the way would show nothing more.
pub struct ToneMap {
    vertex: ID3D11VertexShader,
    pixel: ID3D11PixelShader,
    source: ID3D11ShaderResourceView,
    target: ID3D11RenderTargetView,
    area: D3D11_VIEWPORT,
}

const TONE_MAP: &str = "
Texture2D<float4> desktop : register(t0);
float4 vs(uint i : SV_VertexID) : SV_Position {
    return float4(i == 1 ? 3 : -1, i == 2 ? -3 : 1, 0, 1);
}
float4 ps(float4 at : SV_Position) : SV_Target {
    float3 c = max(desktop.Load(int3(at.xy, 0)).rgb / WHITE, 0);
    float brightest = max(c.r, max(c.g, c.b));
    if (PEAK > 1 && brightest > KNEE) {
        float over = (brightest - KNEE) / (1 - KNEE), most = (PEAK - KNEE) / (1 - KNEE);
        float mapped = over * (1 + over / (most * most)) / (1 + over);
        c *= (KNEE + (1 - KNEE) * mapped) / brightest;
    }
    c = saturate(c);
    return float4(c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055, 1);
}";

impl ToneMap {
    pub fn new(
        gpu: &Gpu,
        source: &ID3D11Texture2D,
        target: &ID3D11Texture2D,
        white: f32,
        peak: f32,
    ) -> Result<Self> {
        let code =
            format!("static const float WHITE = {white:?}, PEAK = {peak:?}, KNEE = 0.8;{TONE_MAP}");
        let (mut vertex, mut pixel, mut from, mut to) = (None, None, None, None);
        unsafe {
            gpu.device.CreateVertexShader(
                &compile(&code, s!("vs"), s!("vs_5_0"))?,
                None,
                Some(&mut vertex),
            )?;
            gpu.device.CreatePixelShader(
                &compile(&code, s!("ps"), s!("ps_5_0"))?,
                None,
                Some(&mut pixel),
            )?;
            gpu.device
                .CreateShaderResourceView(source, None, Some(&mut from))?;
            gpu.device
                .CreateRenderTargetView(target, None, Some(&mut to))?;
        }
        let desc = describe(target);
        Ok(Self {
            vertex: vertex.context("no vertex shader")?,
            pixel: pixel.context("no pixel shader")?,
            source: from.context("no source view")?,
            target: to.context("no target view")?,
            area: D3D11_VIEWPORT {
                Width: desc.Width as f32,
                Height: desc.Height as f32,
                MaxDepth: 1.0,
                ..Default::default()
            },
        })
    }

    pub fn run(&self, gpu: &Gpu) {
        let context = &gpu.context;
        unsafe {
            context.IASetInputLayout(None);
            context.IASetPrimitiveTopology(D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
            context.VSSetShader(&self.vertex, None);
            context.PSSetShader(&self.pixel, None);
            context.PSSetShaderResources(0, Some(&[Some(self.source.clone())]));
            context.RSSetViewports(Some(&[self.area]));
            context.OMSetRenderTargets(Some(&[Some(self.target.clone())]), None);
            context.Draw(3, 0);
            // Bound textures could not be written or converted afterwards.
            context.ClearState();
        }
    }
}

fn compile(code: &str, entry: PCSTR, target: PCSTR) -> Result<Vec<u8>> {
    let (mut shader, mut errors) = (None, None);
    let result = unsafe {
        D3DCompile(
            code.as_ptr().cast(),
            code.len(),
            None,
            None,
            None,
            entry,
            target,
            0,
            0,
            &mut shader,
            Some(&mut errors),
        )
    };
    let bytes = |blob: Option<ID3DBlob>| {
        blob.map_or_else(Vec::new, |blob| unsafe {
            std::slice::from_raw_parts(blob.GetBufferPointer().cast::<u8>(), blob.GetBufferSize())
                .to_vec()
        })
    };
    result.with_context(|| String::from_utf8_lossy(&bytes(errors)).into_owned())?;
    Ok(bytes(shader))
}
