//! Notifications of a linked device as this computer's own.
use crate::api::notices::NoticeInfo;
use anyhow::Result;
use tokio::sync::mpsc::UnboundedReceiver;

pub enum Toast {
    Show(NoticeInfo),
    /// By `NoticeInfo::id`.
    Hide(String),
}

/// Shows what comes in `toasts`. `opened` is called for a click on one, for as long as this runs.
/// `peer` is the fingerprint of the device they are of, `from` its name.
#[cfg(target_os = "linux")]
pub async fn run(
    _peer: &str,
    from: &str,
    mut toasts: UnboundedReceiver<Toast>,
    opened: impl Fn(),
) -> Result<()> {
    use std::collections::HashMap;
    use std::pin::Pin;
    use zbus::export::futures_core::Stream;
    let name = "org.freedesktop.Notifications";
    let bus = zbus::Connection::session().await?;
    let desktop = zbus::Proxy::new(&bus, name, "/org/freedesktop/Notifications", name).await?;
    let mut clicks = desktop.receive_signal("ActionInvoked").await?;
    let mut shown = HashMap::<String, u32>::new();
    loop {
        let click = std::future::poll_fn(|cx| Pin::new(&mut clicks).poll_next(cx));
        tokio::select! {
            toast = toasts.recv() => match toast {
                None => return Ok(()),
                Some(Toast::Hide(id)) => {
                    if let Some(id) = shown.remove(&id) {
                        let _ = desktop.call_method("CloseNotification", &id).await;
                    }
                }
                Some(Toast::Show(notice)) => {
                    // A desktop reads the text as HTML.
                    let text = notice.text.replace('&', "&amp;").replace('<', "&lt;");
                    let hints = HashMap::<&str, zbus::Variant>::new();
                    let known = shown.get(&notice.id).copied().unwrap_or(0);
                    let id = desktop
                        .call("Notify", &(
                            format!("{} · {from}", notice.app),
                            known,
                            "zero-link",
                            title(&notice),
                            text,
                            &["default", "Zero Link"][..],
                            hints,
                            -1,
                        ))
                        .await?;
                    shown.insert(notice.id, id);
                }
            },
            click = click => {
                let Some(click) = click else { return Ok(()) };
                let (id, _): (u32, String) = click.body().deserialize()?;
                if shown.values().any(|shown| *shown == id) {
                    opened();
                }
            }
        }
    }
}

#[cfg(windows)]
pub async fn run(
    peer: &str,
    from: &str,
    mut toasts: UnboundedReceiver<Toast>,
    opened: impl Fn() + Send + Sync + 'static,
) -> Result<()> {
    use std::collections::HashMap;
    use std::sync::Arc;
    use windows::core::HSTRING;
    use windows::Data::Xml::Dom::XmlDocument;
    use windows::Foundation::TypedEventHandler;
    use windows::UI::Notifications::{ToastNotification, ToastNotificationManager};
    register()?;
    let app = HSTRING::from(APP);
    let notifier = ToastNotificationManager::CreateToastNotifierWithId(&app)?;
    let opened = Arc::new(opened);
    // Longer ones Windows does not take.
    let group = HSTRING::from(&peer[..peer.len().min(16)]);
    // Windows tells of a click only while the object is there.
    let mut shown = HashMap::<String, ToastNotification>::new();
    while let Some(toast) = toasts.recv().await {
        match toast {
            Toast::Hide(id) => {
                if shown.remove(&id).is_some() {
                    let history = ToastNotificationManager::History()?;
                    let _ = history.RemoveGroupedTagWithId(&HSTRING::from(id), &group, &app);
                }
            }
            Toast::Show(notice) => {
                let document = XmlDocument::new()?;
                let xml = content(title(&notice), &notice.text, &notice.app, from);
                document.LoadXml(&HSTRING::from(xml))?;
                let toast = ToastNotification::CreateToastNotification(&document)?;
                toast.SetTag(&HSTRING::from(&notice.id))?;
                toast.SetGroup(&group)?;
                // Windows keeps them in a file of its own.
                toast.SetExpiresOnReboot(true)?;
                let opened = Arc::downgrade(&opened);
                toast.Activated(&TypedEventHandler::new(move |_, _| {
                    if let Some(opened) = opened.upgrade() {
                        opened();
                    }
                    Ok(())
                }))?;
                notifier.Show(&toast)?;
                shown.insert(notice.id, toast);
            }
        }
    }
    Ok(())
}

/// The installer removes it again.
#[cfg(windows)]
const APP: &str = "TheeXD.ZeroLink";

/// Windows shows notifications only of apps that it knows: from a shortcut, or from here.
#[cfg(windows)]
fn register() -> Result<()> {
    use windows::core::{w, HSTRING, PCWSTR};
    use windows::Win32::System::Registry::{RegSetKeyValueW, HKEY_CURRENT_USER, REG_SZ};
    let key = HSTRING::from(format!(r"Software\Classes\AppUserModelId\{APP}"));
    let set = |name: PCWSTR, value: &str| {
        let value: Vec<u16> = value.encode_utf16().chain([0]).collect();
        let size = size_of_val(&value[..]) as u32;
        let data = Some(value.as_ptr().cast());
        // SAFETY: `data` is as long as `size` says, and both strings end in a zero.
        unsafe { RegSetKeyValueW(HKEY_CURRENT_USER, &key, name, REG_SZ.0, data, size) }.ok()
    };
    set(w!("DisplayName"), "Zero Link")?;
    let exe = std::env::current_exe()?;
    let icon = exe.with_file_name(r"data\flutter_assets\assets\icon\icon.png");
    set(w!("IconUri"), &icon.to_string_lossy())?;
    Ok(())
}

#[cfg(any(windows, test))]
fn content(title: &str, text: &str, app: &str, from: &str) -> String {
    let [title, text, app, from] = [title, text, app, from].map(|said| {
        let said = said.replace('&', "&amp;").replace('<', "&lt;");
        said.replace('>', "&gt;")
            .replace(['\u{fffe}', '\u{ffff}'], "")
    });
    format!(
        "<toast><visual><binding template=\"ToastGeneric\"><text>{title}</text><text>{text}</text>\
         <text placement=\"attribution\">{app} · {from}</text></binding></visual></toast>"
    )
}

fn title(notice: &NoticeInfo) -> &str {
    if notice.title.is_empty() {
        &notice.app
    } else {
        &notice.title
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn notice() -> NoticeInfo {
        NoticeInfo {
            id: "00000000000000ff".into(),
            app: "Chat".into(),
            title: String::new(),
            text: "<b>a & b</b>".into(),
            time: 0,
            icon: vec![],
            can_answer: false,
            can_dismiss: true,
            alert: true,
        }
    }

    #[test]
    fn what_others_write_stays_text() {
        let content = content(title(&notice()), &notice().text, "Chat", "it's \"me\"");
        assert!(content.contains("<text>Chat</text><text>&lt;b&gt;a &amp; b&lt;/b&gt;</text>"));
        assert_eq!(content.matches("<text").count(), 3);
    }

    /// With a desktop made for it, so on a bus where there is no other.
    #[cfg(target_os = "linux")]
    #[tokio::test]
    #[ignore = "needs dbus-run-session"]
    async fn the_desktop_shows_it_and_tells_of_a_click() {
        use std::collections::HashMap;
        use tokio::sync::mpsc::{unbounded_channel, UnboundedSender};
        use zbus::object_server::SignalEmitter;

        struct Desktop(UnboundedSender<String>);

        #[zbus::interface(name = "org.freedesktop.Notifications")]
        impl Desktop {
            #[allow(clippy::too_many_arguments)]
            async fn notify(
                &self,
                app: String,
                id: u32,
                _icon: String,
                title: String,
                text: String,
                _actions: Vec<String>,
                _hints: HashMap<String, zbus::OwnedVariant>,
                _time: i32,
                #[zbus(signal_emitter)] emitter: SignalEmitter<'_>,
            ) -> u32 {
                let _ = self.0.send(format!("{id} {app}: {title}: {text}"));
                let _ = emitter.action_invoked(6, "default").await;
                let _ = emitter.action_invoked(7, "default").await;
                7
            }

            fn close_notification(&self, id: u32) {
                let _ = self.0.send(format!("close {id}"));
            }

            #[zbus(signal)]
            async fn action_invoked(
                emitter: &SignalEmitter<'_>,
                id: u32,
                action: &str,
            ) -> zbus::Result<()>;
        }

        let (says, mut said) = unbounded_channel();
        let path = "/org/freedesktop/Notifications";
        let _desktop = zbus::connection::Builder::session()
            .serve_at(path, Desktop(says.clone()))
            .name("org.freedesktop.Notifications")
            .build()
            .await
            .unwrap();
        let (toasts, shown) = unbounded_channel();
        let clicked = move || drop(says.send("clicked".into()));
        tokio::spawn(async { run("", "phone", shown, clicked).await.unwrap() });
        let _ = toasts.send(Toast::Show(notice()));
        let text = "Chat: &lt;b>a &amp; b&lt;/b>";
        let first = format!("0 Chat · phone: {text}");
        assert_eq!(said.recv().await.unwrap(), first);
        assert_eq!(said.recv().await.unwrap(), "clicked");
        let _ = toasts.send(Toast::Show(notice()));
        let again = format!("7 Chat · phone: {text}");
        assert_eq!(said.recv().await.unwrap(), again);
        assert_eq!(said.recv().await.unwrap(), "clicked");
        let _ = toasts.send(Toast::Hide(notice().id));
        assert_eq!(said.recv().await.unwrap(), "close 7");
    }

    /// The real one: Windows has it afterwards, and not any more once it is hidden.
    #[cfg(windows)]
    #[tokio::test]
    async fn windows_shows_it() {
        use windows::core::HSTRING;
        use windows::UI::Notifications::ToastNotificationManager;
        let count = || {
            let history = ToastNotificationManager::History().unwrap();
            let history = history.GetHistoryWithId(&HSTRING::from(APP)).unwrap();
            history.Size().unwrap()
        };
        let (toasts, shown) = tokio::sync::mpsc::unbounded_channel();
        let running = tokio::spawn(async { run("ab", "phone", shown, || ()).await });
        for (toast, wanted) in [(Toast::Show(notice()), 1), (Toast::Hide(notice().id), 0)] {
            assert!(toasts.send(toast).is_ok(), "{:?}", running.await);
            let mut tries = 0;
            while count() != wanted {
                assert!(!running.is_finished(), "{:?}", running.await);
                tries += 1;
                assert!(tries < 50, "Windows has {} of them", count());
                tokio::time::sleep(std::time::Duration::from_millis(100)).await;
            }
        }
    }
}
