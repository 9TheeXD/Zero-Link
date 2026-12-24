//! Opens what a linked device asks for, as a double click or the Run box would.
use anyhow::{Result, ensure};
use windows::Win32::System::Com::{COINIT_APARTMENTTHREADED, CoInitializeEx, CoUninitialize};
use windows::Win32::UI::Shell::{
    SEE_MASK_DOENVSUBST, SEE_MASK_FLAG_NO_UI, SEE_MASK_NOASYNC, SHELLEXECUTEINFOW, ShellExecuteExW,
};
use windows::Win32::UI::WindowsAndMessaging::SW_SHOWNORMAL;
use windows::core::HSTRING;

pub async fn open(what: &str, arguments: &str) -> Result<()> {
    ensure!(!what.is_empty(), "nothing to open");
    let (what, arguments) = (HSTRING::from(what), HSTRING::from(arguments));
    let (done, end) = tokio::sync::oneshot::channel();
    // Its own thread, because what the shell loads may want one like that of a window.
    std::thread::spawn(move || {
        let _ = done.send(shell(&what, &arguments));
    });
    end.await?
}

fn shell(what: &HSTRING, arguments: &HSTRING) -> Result<()> {
    let mut info = SHELLEXECUTEINFOW {
        cbSize: size_of::<SHELLEXECUTEINFOW>() as u32,
        // Nobody may be there for a message.
        fMask: SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI | SEE_MASK_DOENVSUBST,
        lpFile: windows::core::PCWSTR(what.as_ptr()),
        lpParameters: windows::core::PCWSTR(arguments.as_ptr()),
        nShow: SW_SHOWNORMAL.0,
        ..Default::default()
    };
    // SAFETY: both texts outlive the call, and this thread is new.
    unsafe {
        let com = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        let opened = ShellExecuteExW(&mut info);
        if com.is_ok() {
            CoUninitialize();
        }
        Ok(opened?)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn runs_a_program_and_says_when_there_is_none() {
        let folder = std::env::temp_dir().join("zero link open test");
        let _ = std::fs::remove_dir_all(&folder);
        let make = format!("/c mkdir \"{}\"", folder.display());
        open("%ComSpec%", &make).await.unwrap();
        for _ in 0..100 {
            if folder.exists() {
                break;
            }
            tokio::time::sleep(std::time::Duration::from_millis(50)).await;
        }
        std::fs::remove_dir(&folder).unwrap();
        assert!(open("no-such-program-here", "").await.is_err());
        assert!(open("", "").await.is_err());
    }
}
