//! Small scripts for the buttons of a deck, in Rhai. They run on the device that holds the deck and
//! reach nothing but what a button can do, waiting, and what the computer tells about itself.
use anyhow::Result;
use rhai::{Dynamic, Engine, EvalAltResult, Map, Position, AST};
use serde_json::json;
use std::rc::Rc;
use std::time::{Duration, Instant};
use tokio::runtime::Handle;
use tokio::time::{sleep_until, Instant as Later};
use tokio_util::sync::CancellationToken;

const MAX_SCRIPT: usize = 16 << 10;
const MAX_TIME: Duration = Duration::from_secs(10 * 60);
const MAX_OPERATIONS: u64 = 1_000_000;

#[derive(Debug, PartialEq)]
pub struct Failure {
    /// Counted from 1. None when no line is to blame.
    pub line: Option<u32>,
    /// In English.
    pub why: String,
}

#[derive(Clone, Copy)]
pub enum Read {
    Load,
    Media,
}

type Fails = Box<EvalAltResult>;

fn engine() -> Engine {
    let mut engine = Engine::new();
    engine
        .set_max_operations(MAX_OPERATIONS)
        .set_max_call_levels(16)
        .set_max_expr_depths(64, 32)
        .set_max_string_size(16 << 10)
        .set_max_array_size(1000)
        .set_max_map_size(1000)
        .set_max_variables(200)
        .set_max_functions(50)
        .disable_symbol("eval")
        .on_print(|_| {})
        .on_debug(|_, _, _| {});
    engine
}

fn failure(why: String, at: Position) -> Failure {
    let line = at.line().and_then(|line| line.try_into().ok());
    Failure { line, why }
}

fn compile(engine: &Engine, script: &str) -> Result<AST, Failure> {
    if script.len() > MAX_SCRIPT {
        return Err(failure("The script is too long".into(), Position::NONE));
    }
    let compiled = engine.compile(script);
    compiled.map_err(|e| failure(e.0.to_string(), e.1))
}

/// What is wrong with how it is written.
pub fn check(script: &str) -> Result<(), Failure> {
    compile(&engine(), script).map(drop)
}

/// Blocks until its end, which `stop` brings early. `act` does what a button does, as in the file
/// of a deck. Needs a tokio runtime.
pub fn run(
    script: &str,
    stop: &CancellationToken,
    act: impl Fn(String) -> Result<()> + 'static,
    read: impl Fn(Read) -> Result<Map> + 'static,
) -> Result<(), Failure> {
    run_for(MAX_TIME, script, stop, act, read)
}

fn run_for(
    time: Duration,
    script: &str,
    stop: &CancellationToken,
    act: impl Fn(String) -> Result<()> + 'static,
    read: impl Fn(Read) -> Result<Map> + 'static,
) -> Result<(), Failure> {
    let mut engine = engine();
    let end = Instant::now() + time;
    let stopped = stop.clone();
    engine.on_progress(move |_| {
        (stopped.is_cancelled() || Instant::now() >= end).then_some(Dynamic::UNIT)
    });

    let act = Rc::new(act);
    let does = |engine: &mut Engine, what: &'static str| {
        let act = act.clone();
        engine.register_fn(what, move |value: &str| {
            fails(act(json!({"do": what, "value": value}).to_string()))
        });
    };
    for what in ["keys", "text", "player", "volume", "power", "page", "open"] {
        does(&mut engine, what);
    }
    let of_program = act.clone();
    let volume = move |value: String, program: &str| {
        fails(of_program(
            json!({"do": "volume", "value": value, "with": program}).to_string(),
        ))
    };
    let (all, one) = (volume.clone(), volume.clone());
    engine
        .register_fn("volume", move |percent: i64| all(percent.to_string(), ""))
        .register_fn("volume", move |percent: i64, program: &str| {
            one(percent.to_string(), program)
        })
        .register_fn("volume", move |value: &str, program: &str| {
            volume(value.into(), program)
        })
        .register_fn("open", move |what: &str, arguments: &str| {
            let ask = json!({"do": "open", "value": what, "with": arguments});
            fails(act(ask.to_string()))
        });

    let read = Rc::new(read);
    let media = read.clone();
    let (stopped, whole) = (stop.clone(), stop.clone());
    engine
        .register_fn("load", move || fails(read(Read::Load)))
        .register_fn("media", move || fails(media(Read::Media)))
        .register_fn("wait", move |seconds: f64| wait(seconds, end, &stopped))
        .register_fn("wait", move |seconds: i64| {
            wait(seconds as f64, end, &whole)
        });

    let compiled = compile(&engine, script)?;
    match engine.run_ast(&compiled) {
        Ok(()) => Ok(()),
        // Whatever else went wrong because of it.
        Err(_) if stop.is_cancelled() => Ok(()),
        Err(e) => {
            let e = e.unwrap_inner();
            let why = match e {
                EvalAltResult::ErrorTerminated(..) => {
                    format!("It ran for more than {} minutes", time.as_secs() / 60)
                }
                EvalAltResult::ErrorRuntime(why, _) => why.to_string(),
                other => {
                    let mut other = other.to_string();
                    // The line is told on its own.
                    if let Some(at) = other.rfind(" (line ") {
                        other.truncate(at);
                    }
                    other
                }
            };
            Err(failure(why, e.position()))
        }
    }
}

fn fails<T>(done: Result<T>) -> Result<T, Fails> {
    done.map_err(|e| format!("{e:#}").into())
}

/// Ends early when the script does, and `on_progress` sees why.
fn wait(seconds: f64, end: Instant, stop: &CancellationToken) {
    let wanted = Duration::try_from_secs_f64(seconds).unwrap_or(if seconds > 0.0 {
        MAX_TIME
    } else {
        Duration::ZERO
    });
    let until = Instant::now().checked_add(wanted).unwrap_or(end).min(end);
    Handle::current().block_on(async {
        tokio::select! {
            () = stop.cancelled() => {}
            () = sleep_until(Later::from_std(until)) => {}
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use anyhow::bail;
    use std::sync::{Arc, Mutex};

    type Did = Arc<Mutex<Vec<String>>>;

    async fn ran(
        time: Duration,
        script: &str,
        stop: &CancellationToken,
    ) -> (Vec<String>, Result<(), Failure>) {
        let did = Did::default();
        let (log, script, stop) = (did.clone(), script.to_owned(), stop.clone());
        let act = move |what: String| {
            if what.contains("refuse") {
                bail!("Not allowed there");
            }
            log.lock().unwrap().push(what);
            Ok(())
        };
        let read = |read| {
            let mut map = Map::new();
            match read {
                Read::Load => map.insert("cpu".into(), 73_i64.into()),
                Read::Media => map.insert("playing".into(), true.into()),
            };
            Ok(map)
        };
        let run = move || run_for(time, &script, &stop, act, read);
        let end = tokio::task::spawn_blocking(run).await.unwrap();
        let did = did.lock().unwrap().clone();
        (did, end)
    }

    async fn fails_with(script: &str) -> Failure {
        let stop = CancellationToken::new();
        ran(MAX_TIME, script, &stop).await.1.unwrap_err()
    }

    #[tokio::test]
    async fn does_what_buttons_do() {
        let script = r#"
            fn twice(what) { for i in 0..2 { keys(what); } }
            if media().playing && load().cpu > 50 && load().gpu == () { twice("Ctrl+C"); }
            wait(0.01); wait(0);
            volume(30); volume("+5", "chrome"); open("code", "-n \"a b\"");
        "#;
        let (did, end) = ran(MAX_TIME, script, &CancellationToken::new()).await;
        assert_eq!(end, Ok(()));
        let copy = r#"{"do":"keys","value":"Ctrl+C"}"#;
        assert_eq!(
            did,
            [
                copy,
                copy,
                r#"{"do":"volume","value":"30","with":""}"#,
                r#"{"do":"volume","value":"+5","with":"chrome"}"#,
                r#"{"do":"open","value":"code","with":"-n \"a b\""}"#,
            ]
        );
    }

    #[tokio::test]
    async fn says_which_line_failed() {
        let wrong = check("keys(\"a\");\nif {").unwrap_err();
        assert_eq!(wrong.line, Some(2));
        let inside = fails_with("fn a() {\n  text(\"refuse\");\n}\na();").await;
        assert_eq!(
            inside,
            Failure {
                line: Some(2),
                why: "Not allowed there".into()
            }
        );
        let unknown = fails_with("let a = 1;\nreboot(a);").await;
        assert_eq!(unknown.line, Some(2));
        assert!(unknown.why.contains("reboot"), "{unknown:?}");
        assert!(!unknown.why.contains("line"), "{unknown:?}");
        assert!(check(&" ".repeat(MAX_SCRIPT + 1)).is_err());
    }

    #[tokio::test]
    async fn hostile_scripts_end() {
        for script in [
            "loop {}",
            "fn a() { a() } a();",
            "let a = \"aaaaaaaa\"; loop { a += a; }",
            "let a = []; loop { a.push(a); }",
            "let a = []; loop { a.push(\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"); }",
            "let a = #{}; let i = 0; loop { i += 1; a[i.to_string()] = a; }",
            "let a = \"\"; a.pad(9000000000, 'x');",
            "let a = []; a.pad(9000000000, 1);",
            "let a = blob(9000000000);",
            "eval(\"keys(1)\")",
            "import \"/etc/passwd\" as a;",
            "open_file(\"/etc/passwd\")",
        ] {
            let started = Instant::now();
            let end = fails_with(script).await;
            assert!(
                started.elapsed() < Duration::from_secs(20),
                "{script}: {end:?}"
            );
        }
        let deep = format!("let a = {}1{};", "(".repeat(5000), ")".repeat(5000));
        assert!(check(&deep).is_err());
    }

    #[tokio::test]
    async fn ends_when_stopped_or_late() {
        let stop = CancellationToken::new();
        let stopper = stop.clone();
        tokio::spawn(async move {
            tokio::time::sleep(Duration::from_millis(100)).await;
            stopper.cancel();
        });
        let started = Instant::now();
        let (did, end) = ran(MAX_TIME, "wait(500); keys(\"a\");", &stop).await;
        assert_eq!((did.len(), end), (0, Ok(())));
        let late = CancellationToken::new();
        let time = Duration::from_millis(100);
        let (did, end) = ran(time, "keys(\"a\"); wait(1e300); keys(\"b\");", &late).await;
        assert_eq!(did.len(), 1);
        assert!(end.unwrap_err().why.contains("minutes"));
        assert!(started.elapsed() < Duration::from_secs(10));
    }
}
