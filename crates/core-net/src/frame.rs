//! Length-prefixed (u32, big endian) `Envelope`s.
use anyhow::{Context, Result, ensure};
use core_proto::{Body, Envelope};
use prost::Message;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};

/// Pings and replies must not wait behind video.
pub const CONTROL_PRIORITY: i32 = i32::MAX;
const MAX_FRAME: usize = 64 * 1024;

/// Not cancel safe: dropping this half way loses the frame boundary.
pub async fn read(stream: &mut (impl AsyncRead + Unpin)) -> Result<Body> {
    let len = stream.read_u32().await? as usize;
    ensure!(len <= MAX_FRAME, "frame of {len} bytes is too large");
    let mut bytes = vec![0; len];
    stream.read_exact(&mut bytes).await?;
    let envelope = Envelope::decode(&bytes[..])?;
    envelope.body.context("unknown message")
}

/// Not cancel safe either.
pub async fn write(stream: &mut (impl AsyncWrite + Unpin), body: Body) -> Result<()> {
    let bytes = Envelope { body: Some(body) }.encode_to_vec();
    let mut frame = u32::try_from(bytes.len())?.to_be_bytes().to_vec();
    frame.extend(bytes);
    Ok(stream.write_all(&frame).await?)
}
