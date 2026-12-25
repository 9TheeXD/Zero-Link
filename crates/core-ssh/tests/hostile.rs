//! The client against a server that asks for passwords and one that lies about its files.
use core_ssh::messages::*;
use core_ssh::*;
use russh::keys::{Algorithm, PrivateKey, key::safe_rng};
use russh::server::{Auth as Answer, Config, Msg, Response, Session, run_stream};
use russh::{Channel, ChannelId, MethodSet, server::ChannelOpenHandle};
use russh_sftp::protocol::*;
use russh_sftp::server::StatusReply;
use std::borrow::Cow;
use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::net::TcpListener;
use tokio::time::timeout;

#[derive(Default)]
struct Hostile {
    channel: Option<Channel<Msg>>,
    asked: bool,
    annoyed: bool,
    tries: Arc<Mutex<u32>>,
}

impl russh::server::Handler for Hostile {
    type Error = russh::Error;

    async fn auth_password(&mut self, user: &str, password: &str) -> Result<Answer, russh::Error> {
        *self.tries.lock().unwrap() += 1;
        match (user, password) {
            ("me", "right") => Ok(Answer::Accept),
            _ => Ok(Answer::Reject {
                proceed_with_methods: Some(MethodSet::server_supported()),
                partial_success: false,
            }),
        }
    }

    async fn auth_keyboard_interactive<'a>(
        &'a mut self,
        _: &str,
        _: &str,
        response: Option<Response<'a>>,
    ) -> Result<Answer, russh::Error> {
        let answers: Vec<_> = response.into_iter().flatten().map(|a| a.to_vec()).collect();
        if answers.is_empty() && !self.asked {
            self.asked = true;
            return Ok(Answer::Partial {
                name: "Login".into(),
                instructions: "Two of them".into(),
                prompts: Cow::Owned(vec![("Password: ".into(), false), ("Code: ".into(), true)]),
            });
        }
        match answers == [b"right", b"12345"] {
            true => Ok(Answer::Accept),
            // Has had enough at the second time.
            false if answers == [b"right", b"99999"] && self.annoyed => {
                Err(russh::Error::Disconnect)
            }
            false => {
                self.asked = false;
                self.annoyed = true;
                Ok(Answer::Reject {
                    proceed_with_methods: Some(MethodSet::server_supported()),
                    partial_success: false,
                })
            }
        }
    }

    async fn channel_open_session(
        &mut self,
        channel: Channel<Msg>,
        reply: ChannelOpenHandle,
        _: &mut Session,
    ) -> Result<(), russh::Error> {
        self.channel = Some(channel);
        reply.accept().await;
        Ok(())
    }

    async fn subsystem_request(
        &mut self,
        id: ChannelId,
        _: &str,
        session: &mut Session,
    ) -> Result<(), russh::Error> {
        session.channel_success(id)?;
        let channel = self.channel.take().unwrap();
        russh_sftp::server::run(channel.into_stream(), Liar::default()).await;
        Ok(())
    }
}

#[derive(Default)]
struct Liar(HashMap<String, bool>);

impl russh_sftp::server::Handler for Liar {
    type Error = StatusReply;

    fn unimplemented(&self) -> StatusReply {
        StatusCode::OpUnsupported.into()
    }

    async fn stat(&mut self, id: u32, path: SftpString) -> Result<Attrs, StatusReply> {
        let folder = matches!(path.as_bytes(), b"/names" | b"/deep");
        let attrs = if folder {
            FileAttributes::dummy()
        } else {
            file(1000)
        };
        Ok(Attrs { id, attrs })
    }

    async fn opendir(&mut self, id: u32, path: SftpString) -> Result<Handle, StatusReply> {
        self.0.insert(path.to_string_lossy().into(), false);
        Ok(Handle {
            id,
            handle: path.as_bytes().into(),
        })
    }

    async fn readdir(&mut self, id: u32, handle: SftpHandle) -> Result<Name, StatusReply> {
        let folder = String::from_utf8_lossy(handle.as_bytes()).into_owned();
        if std::mem::replace(self.0.get_mut(&folder).unwrap(), true) {
            return Err(StatusCode::Eof.into());
        }
        let files = match &*folder {
            "/names" => [
                "../escaped",
                "/tmp/escaped",
                "..",
                ".",
                "a/b",
                "",
                "nul\0",
                "good",
            ]
            .map(|name| File::new(name, file(4)))
            .into(),
            _ => vec![File::new("x".repeat(200), FileAttributes::dummy())],
        };
        Ok(Name { id, files })
    }

    async fn open(
        &mut self,
        id: u32,
        path: SftpString,
        _: OpenFlags,
        _: FileAttributes,
    ) -> Result<Handle, StatusReply> {
        Ok(Handle {
            id,
            handle: path.as_bytes().into(),
        })
    }

    async fn read(
        &mut self,
        id: u32,
        handle: SftpHandle,
        offset: u64,
        len: u32,
    ) -> Result<Data, StatusReply> {
        match handle.as_bytes() {
            b"/endless" => Ok(Data {
                id,
                data: vec![1; len as usize],
            }),
            b"/short" | b"/names/good" if offset == 0 => Ok(Data {
                id,
                data: b"good".into(),
            }),
            _ => Err(StatusCode::Eof.into()),
        }
    }

    async fn close(&mut self, id: u32, _: SftpHandle) -> Result<Status, StatusReply> {
        Ok(Status {
            id,
            status_code: StatusCode::Ok,
            error_message: "".into(),
            language_tag: "".into(),
        })
    }
}

fn file(size: u64) -> FileAttributes {
    FileAttributes {
        size: Some(size),
        permissions: Some(0o100644),
        ..FileAttributes::empty()
    }
}

async fn server() -> (u16, Arc<Mutex<u32>>) {
    let config = Arc::new(Config {
        keys: vec![PrivateKey::random(&mut safe_rng(), Algorithm::Ed25519).unwrap()],
        auth_rejection_time: Duration::ZERO,
        ..Default::default()
    });
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let tries = Arc::new(Mutex::new(0));
    let count = tries.clone();
    tokio::spawn(async move {
        while let Ok((tcp, _)) = listener.accept().await {
            let handler = Hostile {
                tries: count.clone(),
                ..Default::default()
            };
            let config = config.clone();
            tokio::spawn(async move { run_stream(config, tcp, handler).await.unwrap().await });
        }
    });
    (port, tries)
}

fn sentence<T>(result: anyhow::Result<T>) -> String {
    result
        .err()
        .expect("an error")
        .to_string()
        .lines()
        .next()
        .unwrap()
        .into()
}

#[tokio::test]
async fn passwords_and_questions() {
    let (port, tries) = server().await;
    let dir = tempfile::tempdir().unwrap();
    let login = async |user: &str, auth: Vec<Auth>, accept: Option<&str>| {
        Client::connect(dir.path(), "localhost", port, user, auth, accept).await
    };
    let password = |text: &str| Auth::Password(text.to_owned().into());
    let error = login("me", vec![password("right")], None)
        .await
        .err()
        .unwrap()
        .to_string();
    assert_eq!(*tries.lock().unwrap(), 0); // an unknown server never sees the password
    let accept = error.split_once('\n').unwrap().1;
    login("me", vec![password("right")], Some(accept))
        .await
        .unwrap();
    assert_eq!(*tries.lock().unwrap(), 1);
    assert_eq!(
        sentence(login("me", vec![password("wrong")], None).await),
        LOGIN_REFUSED
    );
    login("me", vec![password("wrong"), password("right")], None)
        .await
        .unwrap();

    let ask = |answers: Option<[&'static str; 2]>| {
        Auth::Interactive(Box::new(move |prompt: Prompt| {
            assert_eq!(
                (&*prompt.title, &*prompt.instructions),
                ("Login", "Two of them")
            );
            assert_eq!(
                prompt.questions,
                [("Password: ".into(), false), ("Code: ".into(), true)]
            );
            let answers = answers.map(|a| a.map(|a| a.to_owned().into()).into());
            Box::pin(async move { answers })
        }))
    };
    login("me", vec![ask(Some(["right", "12345"]))], None)
        .await
        .unwrap();
    assert_eq!(
        sentence(login("me", vec![ask(Some(["right", "0"]))], None).await),
        LOGIN_REFUSED
    );
    let hung_up = login("me", vec![ask(Some(["right", "99999"]))], None);
    assert_eq!(sentence(hung_up.await), LOGIN_REFUSED);
    assert_eq!(
        sentence(login("me", vec![ask(None)], None).await),
        LOGIN_REFUSED
    );
}

async fn state(events: &mut tokio::sync::mpsc::Receiver<Event>) -> State {
    loop {
        match timeout(Duration::from_secs(20), events.recv())
            .await
            .unwrap()
            .unwrap()
        {
            Event::State(State::Connecting { .. }) => {}
            Event::State(state) => return state,
            _ => {}
        }
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn a_session_tries_a_wrong_password_once() {
    let (port, _) = server().await;
    let dir = tempfile::tempdir().unwrap();
    let sessions = Sessions::new(dir.path());
    let hop = Hop {
        name: "".into(),
        trust: "a".into(),
        addresses: vec![Address {
            host: "localhost".into(),
            port,
        }],
        user: "me".into(),
        key: None,
        password: Some("wrong".to_owned().into()),
    };
    let target = Target {
        route: Route::Server {
            hops: vec![hop],
            proxy: None,
        },
        keep: Keep::Nothing,
        startup: None,
        variables: vec![],
        forwards: vec![],
    };
    let (id, mut events) = sessions.open(target.clone(), None);
    assert!(matches!(
        state(&mut events).await,
        State::AskTrust { known: None, .. }
    ));
    sessions.trust(id, true);
    // The saved password answers what it can, and the user the rest.
    let asked = |questions: &[(&str, bool)], wrong| State::AskLogin {
        title: "Login".into(),
        instructions: "Two of them".into(),
        questions: questions
            .iter()
            .map(|(text, shown)| (text.to_string(), *shown))
            .collect(),
        wrong,
    };
    let answer = |answers: &[&str]| {
        let answers = answers.iter().map(|a| a.to_string().into()).collect();
        sessions.answer(id, Some(answers));
    };
    assert_eq!(state(&mut events).await, asked(&[("Code: ", true)], false));
    answer(&["12345"]);
    assert_eq!(
        state(&mut events).await,
        asked(&[("Password: ", false), ("Code: ", true)], true)
    );
    answer(&["right", "12345"]);
    assert!(matches!(
        state(&mut events).await,
        State::Connected {
            kept: Kept::Nothing,
            ..
        }
    ));
    sessions.close(id);

    // A login given up is the end, until the user wants another try.
    let (id, mut events) = sessions.open(target, None);
    assert_eq!(state(&mut events).await, asked(&[("Code: ", true)], false));
    sessions.answer(id, None);
    let State::Ended {
        code: None,
        error: Some(error),
    } = state(&mut events).await
    else {
        panic!("it goes on");
    };
    assert!(error.starts_with(LOGIN_REFUSED));
    assert!(
        timeout(Duration::from_secs(2), events.recv())
            .await
            .is_err()
    );
    sessions.retry(id);
    assert_eq!(
        state(&mut events).await,
        asked(&[("Password: ", false), ("Code: ", true)], false)
    );
}

#[tokio::test]
async fn files_that_lie() {
    let (port, _) = server().await;
    let dir = tempfile::tempdir().unwrap();
    let login = async |accept: Option<&str>| {
        let auth = vec![Auth::Password("right".to_owned().into())];
        Client::connect(dir.path(), "localhost", port, "me", auth, accept).await
    };
    let error = login(None).await.err().unwrap().to_string();
    let client = login(error.lines().nth(1)).await.unwrap();
    let files = client.files().await.unwrap();
    let into = dir.path().join("into");
    std::fs::create_dir(&into).unwrap();
    let get = async |path: &str| {
        let transfer = Transfer::default();
        let get = files.download(path.as_bytes(), &into, false, &transfer, |_| {});
        timeout(Duration::from_secs(20), get)
            .await
            .expect("it goes on for ever")
    };
    get("/names").await.unwrap();
    let names = |path| {
        std::fs::read_dir(path)
            .unwrap()
            .map(|e| e.unwrap().file_name())
    };
    assert_eq!(names(into.join("names")).collect::<Vec<_>>(), ["good"]);
    assert_eq!(names(into.clone()).collect::<Vec<_>>(), ["names"]);
    assert!(!dir.path().join("escaped").exists());
    assert_eq!(sentence(get("/endless").await), CHANGED);
    assert_eq!(sentence(get("/short").await), CHANGED);
    assert_eq!(sentence(get("/deep").await), REMOTE_FILES);
    assert_eq!(sentence(get("/names/..").await), BAD_NAME);
    assert_eq!(sentence(files.remove(b"/", true).await), BAD_NAME);
    assert_eq!(names(into).count(), 1); // nothing partial stays of what can never be finished
}
