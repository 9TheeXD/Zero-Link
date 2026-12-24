//! What the encoder and the decoder share of Media Foundation.
use super::gpu::Gpu;
use anyhow::{Context, Result};
use std::mem::ManuallyDrop;
use windows::Win32::Graphics::Direct3D11::ID3D11Texture2D;
use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::Com::{
    CO_MTA_USAGE_COOKIE, CoDecrementMTAUsage, CoIncrementMTAUsage, CoTaskMemFree,
};
use windows::core::{GUID, Interface};

/// Keeps COM and Media Foundation running. It does not depend on a thread, so the owner may move
/// between threads or live on one with a single threaded apartment.
pub struct MediaFoundation(CO_MTA_USAGE_COOKIE);

impl MediaFoundation {
    pub fn start() -> Result<Self> {
        let cookie = unsafe { CoIncrementMTAUsage() }?;
        if let Err(e) = unsafe { MFStartup(MF_VERSION, MFSTARTUP_LITE) } {
            let _ = unsafe { CoDecrementMTAUsage(cookie) };
            return Err(e.into());
        }
        Ok(Self(cookie))
    }
}

impl Drop for MediaFoundation {
    fn drop(&mut self) {
        unsafe {
            let _ = MFShutdown();
            let _ = CoDecrementMTAUsage(self.0);
        }
    }
}

/// The transforms that turn the first format into the second one.
pub fn list(
    category: GUID,
    kind: MFT_ENUM_FLAG,
    (from, to): (&GUID, &GUID),
    attributes: Option<&IMFAttributes>,
) -> Result<Vec<IMFActivate>> {
    let video = |subtype: &GUID| MFT_REGISTER_TYPE_INFO {
        guidMajorType: MFMediaType_Video,
        guidSubtype: *subtype,
    };
    let (mut list, mut count) = (std::ptr::null_mut(), 0);
    unsafe {
        MFTEnum2(
            category,
            kind | MFT_ENUM_FLAG_SORTANDFILTER,
            Some(&video(from)),
            Some(&video(to)),
            attributes,
            &mut list,
            &mut count,
        )
        .context("list codecs")?;
        // Reading moves each reference out, so only the array itself is left to free.
        let found = (0..count as usize)
            .filter_map(|i| list.add(i).read())
            .collect();
        CoTaskMemFree(Some(list.cast()));
        Ok(found)
    }
}

pub fn device_manager(gpu: &Gpu) -> Result<IMFDXGIDeviceManager> {
    let (mut token, mut manager) = (0, None);
    unsafe { MFCreateDXGIDeviceManager(&mut token, &mut manager) }?;
    let manager: IMFDXGIDeviceManager = manager.context("no device manager")?;
    unsafe { manager.ResetDevice(&gpu.device, token) }?;
    Ok(manager)
}

/// Progressive BT.709 limited range video.
pub fn video_type(subtype: &GUID, (width, height): (u32, u32), fps: u32) -> Result<IMFMediaType> {
    let pair = |a: u32, b: u32| u64::from(a) << 32 | u64::from(b);
    unsafe {
        let kind = MFCreateMediaType()?;
        kind.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)?;
        kind.SetGUID(&MF_MT_SUBTYPE, subtype)?;
        kind.SetUINT64(&MF_MT_FRAME_SIZE, pair(width, height))?;
        kind.SetUINT64(&MF_MT_FRAME_RATE, pair(fps, 1))?;
        kind.SetUINT64(&MF_MT_PIXEL_ASPECT_RATIO, pair(1, 1))?;
        kind.SetUINT32(&MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive.0 as u32)?;
        kind.SetUINT32(&MF_MT_VIDEO_PRIMARIES, MFVideoPrimaries_BT709.0 as u32)?;
        kind.SetUINT32(&MF_MT_TRANSFER_FUNCTION, MFVideoTransFunc_709.0 as u32)?;
        kind.SetUINT32(&MF_MT_YUV_MATRIX, MFVideoTransferMatrix_BT709.0 as u32)?;
        kind.SetUINT32(&MF_MT_VIDEO_NOMINAL_RANGE, MFNominalRange_16_235.0 as u32)?;
        Ok(kind)
    }
}

pub fn memory(data: &[u8]) -> Result<IMFMediaBuffer> {
    let len = u32::try_from(data.len())?;
    unsafe {
        let buffer = MFCreateMemoryBuffer(len)?;
        let mut to = std::ptr::null_mut();
        buffer.Lock(&mut to, None, None)?;
        to.copy_from_nonoverlapping(data.as_ptr(), data.len());
        buffer.Unlock()?;
        buffer.SetCurrentLength(len)?;
        Ok(buffer)
    }
}

pub fn surface(texture: &ID3D11Texture2D) -> Result<IMFMediaBuffer> {
    unsafe {
        let buffer = MFCreateDXGISurfaceBuffer(&ID3D11Texture2D::IID, texture, 0, false)?;
        // It starts out empty as far as Media Foundation is concerned.
        buffer.SetCurrentLength(buffer.cast::<IMF2DBuffer>()?.GetContiguousLength()?)?;
        Ok(buffer)
    }
}

/// `time` and `duration` in microseconds. `time` may come from a peer, so it must not panic.
pub fn sample(
    buffer: &IMFMediaBuffer,
    time: u64,
    duration: u64,
) -> windows::core::Result<IMFSample> {
    unsafe {
        let sample = MFCreateSample()?;
        sample.AddBuffer(buffer)?;
        sample.SetSampleTime(time.wrapping_mul(10) as i64)?;
        sample.SetSampleDuration((duration * 10) as i64)?;
        Ok(sample)
    }
}

/// The next output, or `None` when the transform wants more input first.
pub fn output(mft: &IMFTransform, stream: u32) -> windows::core::Result<Option<IMFSample>> {
    let info = unsafe { mft.GetOutputStreamInfo(stream) }?;
    let provides = MFT_OUTPUT_STREAM_PROVIDES_SAMPLES.0 | MFT_OUTPUT_STREAM_CAN_PROVIDE_SAMPLES.0;
    let own = if info.dwFlags & provides as u32 == 0 {
        // 16 byte alignment, the most a transform asks for.
        let buffer = unsafe { MFCreateAlignedMemoryBuffer(info.cbSize.max(1), 15) }?;
        Some(sample(&buffer, 0, 0)?)
    } else {
        None
    };
    let mut buffer = MFT_OUTPUT_DATA_BUFFER {
        dwStreamID: stream,
        pSample: ManuallyDrop::new(own),
        ..Default::default()
    };
    let mut status = 0;
    let result = unsafe { mft.ProcessOutput(0, std::slice::from_mut(&mut buffer), &mut status) };
    let sample = ManuallyDrop::into_inner(buffer.pSample);
    drop(ManuallyDrop::into_inner(buffer.pEvents));
    match result {
        Ok(()) => Ok(sample),
        Err(e) if e.code() == MF_E_TRANSFORM_NEED_MORE_INPUT => Ok(None),
        Err(e) => Err(e),
    }
}

pub fn with_bytes<R>(sample: &IMFSample, read: impl FnOnce(&[u8]) -> R) -> Result<R> {
    unsafe {
        let buffer = sample.ConvertToContiguousBuffer()?;
        let (mut data, mut len) = (std::ptr::null_mut(), 0);
        buffer.Lock(&mut data, None, Some(&mut len))?;
        let result = if data.is_null() {
            read(&[])
        } else {
            read(std::slice::from_raw_parts(data, len as usize))
        };
        buffer.Unlock()?;
        Ok(result)
    }
}
