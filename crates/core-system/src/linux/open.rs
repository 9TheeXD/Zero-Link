//! Opens what a linked device asks for. Nothing here is ever read by a shell.
use anyhow::{Context, Result, bail, ensure};
use std::env;
use std::ffi::OsStr;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::time::Duration;
use tokio::process::{Child, Command};
use tokio::time::timeout;

#[derive(Debug, PartialEq)]
enum Way {
    Run(PathBuf),
    /// With the program the desktop has for it.
    Hand(String),
}

pub async fn open(what: &str, arguments: &str) -> Result<()> {
    let arguments = shlex::split(arguments).context("A quote in the arguments does not end")?;
    match way(what)? {
        Way::Run(program) => {
            start(program.as_os_str(), &arguments)?;
            Ok(())
        }
        Way::Hand(what) => {
            ensure!(arguments.is_empty(), "Only programs take arguments");
            let mut hand = start(OsStr::new("xdg-open"), &[what]).context("xdg-open")?;
            // Some keep it running for as long as the program is there.
            if let Ok(done) = timeout(Duration::from_secs(3), hand.wait()).await {
                ensure!(done?.success(), "No program there opens it");
            }
            Ok(())
        }
    }
}

fn way(what: &str) -> Result<Way> {
    if let Some((scheme, _)) = what.split_once(':') {
        let plain = |c: char| c.is_ascii_alphanumeric() || "+-.".contains(c);
        if scheme.starts_with(|c: char| c.is_ascii_alphabetic()) && scheme.chars().all(plain) {
            return Ok(Way::Hand(what.into()));
        }
    }
    let home = env::home_dir().unwrap_or_default();
    let path = match what.strip_prefix("~/") {
        Some(rest) => home.join(rest),
        None if what.contains('/') => home.join(what),
        None => {
            let folders = env::var_os("PATH").unwrap_or_default();
            let mut programs = env::split_paths(&folders).map(|folder| folder.join(what));
            let program = programs.find(|program| runs(program));
            return Ok(Way::Run(
                program.with_context(|| format!("There is no program {what}"))?,
            ));
        }
    };
    if !path.exists() {
        bail!("{} is not there", path.display());
    }
    if runs(&path) {
        return Ok(Way::Run(path));
    }
    let path = path.to_str().context("a name that is not text")?;
    Ok(Way::Hand(path.into()))
}

fn runs(path: &Path) -> bool {
    let about = path.metadata();
    about.is_ok_and(|about| about.is_file() && about.permissions().mode() & 0o111 != 0)
}

/// What an AppImage sets for this app (`packaging/linux/AppRun`), as in core-ssh.
const APPIMAGE: [&str; 7] = [
    "APPDIR",
    "APPIMAGE",
    "ARGV0",
    "OWD",
    "GST_PLUGIN_SCANNER_1_0",
    "GST_PLUGIN_SYSTEM_PATH_1_0",
    "GST_REGISTRY_1_0",
];

/// It goes on when this app ends.
fn start(program: &OsStr, arguments: &[String]) -> Result<Child> {
    let mut command = Command::new(program);
    command
        .args(arguments)
        .current_dir(env::home_dir().unwrap_or("/".into()))
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .process_group(0);
    for name in APPIMAGE {
        command.env_remove(name);
    }
    Ok(command.spawn()?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    #[test]
    fn tells_programs_from_the_rest() {
        let hand = |what: &str| Way::Hand(what.into());
        let folder = tempfile::tempdir().unwrap();
        let file = folder.path().join("notes; reboot.txt");
        fs::write(&file, "").unwrap();
        let file = file.to_str().unwrap();
        for what in [
            "https://example.com/?a=1&b=$(id)",
            "mailto:a@b.c",
            file,
            "/",
        ] {
            assert_eq!(way(what).unwrap(), hand(what));
        }
        assert!(matches!(way("sh").unwrap(), Way::Run(sh) if sh.ends_with("sh")));
        assert_eq!(way("/bin/sh").unwrap(), Way::Run("/bin/sh".into()));
        for what in ["", "-h", "sh -c id", "../nothing/here", "no-such-program"] {
            assert!(way(what).is_err(), "{what:?}");
        }
    }

    #[tokio::test]
    async fn arguments_stay_as_they_are() {
        let folder = tempfile::tempdir().unwrap();
        let script = folder.path().join("run me");
        let out = folder.path().join("out");
        let text = format!(
            "#!/bin/sh\nprintf '%s|' \"$@\" > '{0}.new'\nmv '{0}.new' '{0}'\n",
            out.display()
        );
        fs::write(&script, text).unwrap();
        fs::set_permissions(&script, fs::Permissions::from_mode(0o755)).unwrap();
        let script = script.to_str().unwrap();
        open(script, r#"one "two words" $(id) ;reboot 'it is'"#)
            .await
            .unwrap();
        for _ in 0..100 {
            if out.exists() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        let said = fs::read_to_string(out).unwrap();
        assert_eq!(said, "one|two words|$(id)|;reboot|it is|");
        assert!(open(script, "\"").await.is_err());
        assert!(open("https://example.com", "more").await.is_err());
    }
}
