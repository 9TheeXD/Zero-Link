//! What the buttons of a deck do on linked computers, and their scripts. Logic lives in
//! `crate::deck`. The computer checks on every use that its owner lets this device do it.
use crate::deck::{self, script};
use crate::frb_generated::StreamSink;
use anyhow::{ensure, Context, Result};
use core_net::proto::{DeckAct, KeysTogether, OpenThere};
use flutter_rust_bridge::{frb, DartFnFuture};
use std::collections::HashMap;
use std::sync::{Arc, Mutex, PoisonError};
use tokio::runtime::Handle;
use tokio_util::sync::CancellationToken;

/// By the number that Dart gave them.
static RUNS: Mutex<Option<HashMap<u32, CancellationToken>>> = Mutex::new(None);

fn runs<T>(change: impl FnOnce(&mut HashMap<u32, CancellationToken>) -> T) -> T {
    let mut runs = RUNS.lock().unwrap_or_else(PoisonError::into_inner);
    change(runs.get_or_insert_default())
}

pub struct ScriptFailure {
    /// Counted from 1. Null when no line is to blame.
    pub line: Option<u32>,
    /// In English.
    pub why: String,
}

impl From<script::Failure> for ScriptFailure {
    fn from(script::Failure { line, why }: script::Failure) -> Self {
        Self { line, why }
    }
}

async fn act(fingerprint: &str, act: DeckAct) -> Result<()> {
    deck::act(&super::link::node()?, fingerprint, act).await
}

/// USB HID usages, keyboard page. They go down together.
pub async fn press_keys(fingerprint: String, usages: Vec<u32>) -> Result<()> {
    act(&fingerprint, DeckAct::Keys(KeysTogether { usages })).await
}

pub async fn type_text(fingerprint: String, text: String) -> Result<()> {
    act(&fingerprint, DeckAct::Text(text)).await
}

/// A program with its arguments, a file, a folder or a web address.
pub async fn open_there(fingerprint: String, what: String, arguments: String) -> Result<()> {
    act(&fingerprint, DeckAct::Open(OpenThere { what, arguments })).await
}

/// The program with the focus, at every change, until Dart stops listening, the link ends or the
/// permission is taken back. Empty is none, and null a system that does not tell.
pub async fn watch_front(fingerprint: String, sink: StreamSink<Option<String>>) -> Result<()> {
    let told = |front: core_net::proto::FrontProgram| {
        let name = (!front.unknown).then_some(front.name);
        sink.add(name).is_ok()
    };
    // The end of the stream says it all.
    let _ = deck::watch_front(&super::link::node()?, &fingerprint, told).await;
    Ok(())
}

/// Null when it is written well.
#[frb(sync)]
pub fn check_script(script: String) -> Option<ScriptFailure> {
    script::check(&script).err().map(Into::into)
}

/// Null once it is through, or was stopped. `act` gets what a button does, written as in the file
/// of a deck, and answers why it was not done, or nothing.
pub async fn run_script(
    run: u32,
    fingerprint: String,
    script: String,
    act: impl Fn(String) -> DartFnFuture<String> + Send + Sync + 'static,
) -> Result<Option<ScriptFailure>> {
    let node = super::link::node()?;
    let stop = CancellationToken::new();
    runs(|runs| runs.insert(run, stop.clone()));
    let runtime = Handle::current();
    let act = Arc::new(act);
    let running = move || {
        let (doer, stopped) = (runtime.clone(), stop.clone());
        let does = move |what: String| {
            let error = doer.block_on(async {
                tokio::select! {
                    error = act(what) => Some(error),
                    () = stopped.cancelled() => None,
                }
            });
            let error = error.context("stopped")?;
            ensure!(error.is_empty(), error);
            Ok(())
        };
        let read = move |what| runtime.block_on(deck::read(&node, &fingerprint, what));
        script::run(&script, &stop, does, read)
    };
    let end = tokio::task::spawn_blocking(running).await;
    runs(|runs| runs.remove(&run));
    Ok(end?.err().map(Into::into))
}

#[frb(sync)]
pub fn stop_script(run: u32) {
    if let Some(stop) = runs(|runs| runs.remove(&run)) {
        stop.cancel();
    }
}
