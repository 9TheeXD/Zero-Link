//! With a real session bus and sound server, both of its own.
use super::*;
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex};
use std::thread::sleep;
use zbus::OwnedObjectPath;

struct About;

#[zbus::interface(name = "org.mpris.MediaPlayer2")]
impl About {
    #[zbus(property)]
    fn identity(&self) -> &str {
        "Test Player"
    }
}

struct Song(Arc<Mutex<Vec<String>>>);

#[zbus::interface(name = "org.mpris.MediaPlayer2.Player")]
impl Song {
    #[zbus(property)]
    fn playback_status(&self) -> &str {
        "Playing"
    }

    #[zbus(property)]
    fn metadata(&self) -> HashMap<&str, Variant<'_>> {
        let track = ObjectPath::try_from("/track/7").unwrap();
        HashMap::from([
            ("mpris:trackid", Variant::from(track)),
            ("mpris:length", Variant::from(200_000_000_i64)),
            ("xesam:title", Variant::from("เพลง")),
            ("xesam:artist", Variant::from(vec!["A", "B"])),
        ])
    }

    #[zbus(property)]
    fn position(&self) -> i64 {
        61_500_000
    }

    #[zbus(property)]
    fn can_seek(&self) -> bool {
        true
    }

    #[zbus(property)]
    fn can_go_next(&self) -> bool {
        true
    }

    fn play_pause(&self) {
        self.0.lock().unwrap().push("PlayPause".into());
    }

    fn set_position(&self, track: OwnedObjectPath, to: i64) {
        self.0.lock().unwrap().push(format!("{track} {to}"));
    }
}

struct Running(Child);

impl Drop for Running {
    fn drop(&mut self) {
        let _ = self.0.kill();
    }
}

fn run(program: &str, arguments: &[&str]) -> Running {
    let mut command = Command::new(program);
    command.args(arguments).stderr(Stdio::null());
    let running = Running(command.spawn().unwrap());
    sleep(Duration::from_secs(1));
    running
}

/// Run it with `dbus-run-session`, and `XDG_RUNTIME_DIR` set to an empty folder.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "needs pulseaudio and a session bus"]
async fn a_player_and_volumes() {
    let load = "module-null-sink sink_name=test";
    let load = ["-n", "-L", load, "-L", "module-native-protocol-unix"];
    let _server = run("pulseaudio", &load);
    let _sound = run("pacat", &["--client-name=Sound", "/dev/zero"]);
    pactl(&["set-sink-volume", "test", "50%", "25%"])
        .await
        .unwrap();
    let pressed = Arc::new(Mutex::new(vec![]));
    let _player = zbus::connection::Builder::session()
        .name("org.mpris.MediaPlayer2.test")
        .serve_at(PATH, About)
        .serve_at(PATH, Song(pressed.clone()))
        .build()
        .await
        .unwrap();

    let state = media().await;
    let song = Player {
        id: "org.mpris.MediaPlayer2.test".into(),
        name: "Test Player".into(),
        title: "เพลง".into(),
        artist: "A, B".into(),
        playing: true,
        position: 61_500,
        length: 200_000,
        can_seek: true,
        can_next: true,
        can_previous: false,
    };
    assert_eq!(state.players, [song]);
    assert_eq!(state.main.unwrap().percent, 50);
    let [program] = &state.programs[..] else {
        panic!("{:?}", state.programs);
    };
    assert_eq!((&*program.id, &*program.name), ("pacat", "Sound"));

    for press in [Press::PlayPause(()), Press::Seek(90_000)] {
        let key = core_proto::MediaKey {
            player: String::new(),
            press: Some(press),
        };
        act(MediaAct::Key(key)).await.unwrap();
    }
    assert_eq!(*pressed.lock().unwrap(), ["PlayPause", "/track/7 90000000"]);

    set("", VolumeChange::By(30)).await.unwrap();
    set("pacat", VolumeChange::To(10)).await.unwrap();
    set("pacat", VolumeChange::ToggleMute(())).await.unwrap();
    let state = media().await;
    assert_eq!(state.main.unwrap().percent, 80);
    // The right side stays half as loud.
    let (main, _) = sound().await.unwrap();
    assert_eq!(channels(&main.unwrap()), [52429.0, 26214.0]);
    assert_eq!(state.programs[0].percent, 10);
    assert!(state.programs[0].muted);
    assert!(set("--help", VolumeChange::To(1)).await.is_err());
}
