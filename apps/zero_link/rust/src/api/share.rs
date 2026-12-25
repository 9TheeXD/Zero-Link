//! Files and what is copied, for linked devices. Logic lives in `crate::share`.
use crate::frb_generated::StreamSink;
use crate::screen::Screen;
use crate::share::Share;
use anyhow::{Context, Result};
use core_input::clipboard::Copied;
use core_net::Node;
use std::sync::{Arc, OnceLock};

static SHARE: OnceLock<Arc<Share>> = OnceLock::new();

pub(crate) fn share() -> Result<&'static Arc<Share>> {
    SHARE.get().context("The link is not started")
}

pub(super) fn start(node: &Node, screen: &Arc<Screen>) {
    SHARE.get_or_init(|| Share::start(node, screen.clone()));
}

pub(super) fn forget(fingerprint: &str) {
    if let Some(share) = SHARE.get() {
        share.forget(fingerprint);
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum TransferState {
    /// The owner of the receiving device has not answered yet.
    Asked,
    Running,
    /// The link is gone. It goes on once that is back.
    Paused,
    Done,
    Refused,
    /// By either side.
    Cancelled,
    /// The receiving device has no space left.
    NoSpace,
    /// The receiving device could not save it. `detail` says why, there only.
    NotSaved,
    /// The sending device could not read a file, or it has changed. `detail` names it, there only.
    Unreadable,
    /// The receiving device cannot ask its owner now.
    Unavailable,
}

/// Files on their way from one device to the other, as one.
#[derive(Clone, Debug)]
pub struct TransferInfo {
    pub id: u32,
    /// The other device.
    pub fingerprint: String,
    pub incoming: bool,
    /// The first few, safe to show.
    pub names: Vec<String>,
    pub count: u32,
    /// Bytes.
    pub total: u64,
    pub done: u64,
    pub state: TransferState,
    pub detail: String,
}

#[derive(Clone, Debug)]
pub enum ShareEvent {
    /// How it is now. Nothing follows an end.
    Transfer { transfer: TransferInfo },
    /// For the clipboard, where Rust cannot write it itself.
    Text { fingerprint: String, text: String },
    /// Like `Text`, only on phones and tablets. A PNG that is safe to unpack.
    Picture { fingerprint: String, png: Vec<u8> },
}

/// Events from now on, after what is still running. Until this is called, nobody can send files
/// here. They arrive in `folder`; Android 10 and later put them in the shared Downloads instead.
pub fn share_events(folder: String, sink: StreamSink<ShareEvent>) -> Result<()> {
    // Fails only when Dart stopped listening.
    share()?.listen(folder.into(), move |event| drop(sink.add(event)));
    Ok(())
}

/// Offers files to a linked device, and gives the id of the transfer. An error means that nothing
/// was offered: too many at once, or one that cannot be read.
pub async fn send_files(fingerprint: String, paths: Vec<String>) -> Result<u32> {
    share()?.send(fingerprint, paths).await
}

/// Draws the owner of a computer to this app while another window is in front. Phones have their own
/// notifications.
pub async fn call_owner(title: String, text: String) {
    crate::share::call_owner(&title, &text).await;
}

/// The owner's answer to files that another device offers.
pub fn answer_files(id: u32, accept: bool) -> Result<()> {
    share()?.answer(id, accept);
    Ok(())
}

/// Ends a transfer in either direction. What has arrived completely stays.
pub fn cancel_files(id: u32) -> Result<()> {
    share()?.cancel(id);
    Ok(())
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum ClipboardSent {
    Sent,
    /// The other device did not take it.
    NotSent,
    /// No text or picture, one that is too large, or a secret of a password manager.
    Nothing,
    /// The other device knows no pictures.
    TooOld,
}

/// Puts what is in the clipboard of this computer in that of a linked device, which has to allow it.
pub async fn send_clipboard(fingerprint: String) -> Result<ClipboardSent> {
    Ok(share()?.send_clipboard(&fingerprint).await)
}

/// Like `send_clipboard`, on phones, where Rust cannot read theirs. False if it did not take it.
pub async fn send_text(fingerprint: String, text: String) -> Result<bool> {
    Ok(share()?.send_copy(&fingerprint, &Copied::Text(text)).await)
}

/// Like `send_text`, for a PNG. False too for one that is too large, or that the other device is too
/// old for.
pub async fn send_picture(fingerprint: String, png: Vec<u8>) -> Result<bool> {
    Ok(share()?
        .send_copy(&fingerprint, &Copied::Picture(png))
        .await)
}
