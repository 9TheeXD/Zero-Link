//! Notifications of phones for linked devices. Logic lives in `crate::notices`.
use crate::frb_generated::StreamSink;
use crate::notices::Notices;
use anyhow::{Context, Result};
use core_net::{Node, Notice};
use std::sync::{Arc, OnceLock};

static NOTICES: OnceLock<Arc<Notices>> = OnceLock::new();

pub(crate) fn notices() -> Result<&'static Arc<Notices>> {
    NOTICES.get().context("The link is not started")
}

pub(super) fn start(node: &Node) {
    NOTICES.get_or_init(|| {
        #[cfg(target_os = "android")]
        let source = Some(crate::android::notices());
        #[cfg(not(target_os = "android"))]
        let source = None;
        Notices::new(node.clone(), source)
    });
}

/// One notification. All of it comes from the other device, but is safe to show.
#[derive(Clone, Debug, PartialEq)]
pub struct NoticeInfo {
    pub id: String,
    /// The name of the app.
    pub app: String,
    pub title: String,
    pub text: String,
    /// Milliseconds since 1970.
    pub time: i64,
    /// A small PNG, or empty.
    pub icon: Vec<u8>,
    pub can_answer: bool,
    pub can_dismiss: bool,
    /// New, and loud enough there to call its owner.
    pub alert: bool,
}

impl From<Notice> for NoticeInfo {
    fn from(notice: Notice) -> Self {
        Self {
            id: format!("{:016x}", notice.id),
            app: notice.app,
            title: notice.title,
            text: notice.text,
            time: notice.time as i64,
            icon: notice.icon,
            can_answer: notice.can_answer,
            can_dismiss: notice.can_dismiss,
            alert: notice.alert,
        }
    }
}

#[derive(Clone, Debug, PartialEq)]
pub enum NoticeEvent {
    /// New, or in place of the one with the same id.
    Shown {
        notice: NoticeInfo,
    },
    Gone {
        id: String,
    },
    /// This computer showed one as its own, and it was clicked.
    Opened,
}

/// The notifications of a linked device that lets this one read them: first all that are there,
/// then every change. Ends with the link, or when its owner turns it off. A computer also shows the
/// new ones as its own.
pub async fn watch_notices(fingerprint: String, sink: StreamSink<NoticeEvent>) -> Result<()> {
    // How it ends does not matter to Dart, which looks at the link.
    let _ = notices()?
        .watch_here(&fingerprint, move |event| sink.add(event).is_ok())
        .await;
    Ok(())
}

/// False when it could not be done there, for example because it is gone.
pub async fn dismiss_notice(fingerprint: String, id: String) -> Result<bool> {
    notices()?.ask(&fingerprint, &id, None).await
}

/// Like `dismiss_notice`, for one that can be answered.
pub async fn answer_notice(fingerprint: String, id: String, text: String) -> Result<bool> {
    notices()?.ask(&fingerprint, &id, Some(text)).await
}
