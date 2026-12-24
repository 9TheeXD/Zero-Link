//! The life of one connection: dial or accept, `Hello` and its answer, then pings until it ends.
use crate::lan::{self, Way};
use crate::messages::{self, detailed};
use crate::node::{Event, Node, Peer, Route};
use crate::outside::{Callers, OutsideState};
use crate::pairing::{self, Attempt, CLIENT_PROOF, HOST_PROOF};
use crate::{frame, frame::CONTROL_PRIORITY, named, tls, tls::Expected};
use anyhow::{Context, Error, Result, anyhow, bail, ensure};
use core_proto::{
    Body, DeviceOs, Grants, Hello, PROTOCOL_MINOR, PROTOCOL_VERSION, Reach, RejectReason, Welcome,
};
use quinn::{Connection, ConnectionError, Endpoint, Incoming, RecvStream, SendStream};
use std::env::consts::OS;
use std::net::SocketAddr;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::io::AsyncReadExt;
use tokio::sync::Semaphore;
use tokio::time::{MissedTickBehavior, interval, timeout};

const HANDSHAKE_TIMEOUT: Duration = Duration::from_secs(5);
// shortcut: one cap for the whole LAN, so a flooder there can block logins; cap per address there too
// when that happens. Callers from the internet have their own slots and `Callers`.
const MAX_UNAUTHENTICATED: usize = 32;
const MAX_UNAUTHENTICATED_OUTSIDE: usize = 8;
const MAX_STORED_ADDRESSES: usize = 8;
const PING_INTERVAL: Duration = Duration::from_secs(1);

/// What callers have to share until we know who they are.
pub(crate) struct Door {
    inside: Arc<Semaphore>,
    outside: Arc<Semaphore>,
    callers: Mutex<Callers>,
}

impl Default for Door {
    fn default() -> Self {
        Self {
            inside: Arc::new(Semaphore::new(MAX_UNAUTHENTICATED)),
            outside: Arc::new(Semaphore::new(MAX_UNAUTHENTICATED_OUTSIDE)),
            callers: Mutex::default(),
        }
    }
}

struct Session {
    peer: String,
    way: Way,
    connection: Connection,
    send: SendStream,
    recv: RecvStream,
}

/// How to know the host we dial, and what makes it let us in.
pub(crate) enum How {
    Paired(String),
    /// Fingerprint and one-time token, from the QR code.
    Token(String, String),
    Digits(String),
}

impl Node {
    pub(crate) async fn accept_peers(self, endpoint: Endpoint, door: Arc<Door>) {
        while let Some(incoming) = endpoint.accept().await {
            let caller = incoming.remote_address().ip();
            let outside = !lan::is_local(caller, incoming.local_ip());
            if outside {
                if self.outside().borrow().state == OutsideState::Off {
                    incoming.ignore();
                    continue;
                }
                // Whoever lies about its address never gets more than this one small packet, and
                // costs us nothing.
                if !incoming.remote_address_validated() {
                    let _ = incoming.retry();
                    continue;
                }
                if !door.callers.lock().unwrap().may_try(caller) {
                    incoming.ignore();
                    continue;
                }
            }
            let slots = if outside { &door.outside } else { &door.inside };
            let Ok(slot) = slots.clone().try_acquire_owned() else {
                incoming.refuse();
                continue;
            };
            let (node, door) = (self.clone(), door.clone());
            tokio::spawn(async move {
                let guest = timeout(HANDSHAKE_TIMEOUT, node.authorize(incoming, outside)).await;
                drop(slot);
                if outside && matches!(guest, Ok(Ok(_))) {
                    door.callers.lock().unwrap().proven(caller);
                }
                if let Ok(Ok((session, welcome))) = guest {
                    node.run(session, Some(Body::Welcome(welcome))).await;
                }
            });
        }
    }

    async fn authorize(&self, incoming: Incoming, outside: bool) -> Result<(Session, Welcome)> {
        let connection = incoming.await?;
        let peer = tls::peer_fingerprint(&connection)?;
        // The internet gets nothing but the handshake without a certificate that we know.
        let known = self.state().store.peers().contains_key(&peer);
        ensure!(known || !outside, "a stranger from outside");
        let way = match outside {
            true => Way::Internet,
            false => lan::way(connection.remote_address().ip()),
        };
        let (send, recv) = connection.accept_bi().await?;
        let _ = send.set_priority(CONTROL_PRIORITY);
        let mut session = Session {
            peer,
            way,
            connection,
            send,
            recv,
        };
        match self.interview(&mut session).await? {
            Ok(welcome) => Ok((session, welcome)),
            Err(reason) => {
                frame::write(&mut session.send, Body::Reject(reason.into())).await?;
                // Closing now could overtake the answer. The client closes once it has read it.
                let _ = timeout(Duration::from_secs(1), session.connection.closed()).await;
                session.connection.close(0u32.into(), b"rejected");
                bail!("rejected: {reason:?}")
            }
        }
    }

    /// The outer error is a peer that breaks the protocol, which gets no answer.
    async fn interview(&self, session: &mut Session) -> Result<Result<Welcome, RejectReason>> {
        let Body::Hello(hello) = frame::read(&mut session.recv).await? else {
            bail!("expected Hello");
        };
        if hello.version != PROTOCOL_VERSION {
            return Ok(Err(RejectReason::VersionMismatch));
        }
        // Pairing is for devices that are here.
        let pairs = hello.digits_message.is_some() || hello.pairing_token.is_some();
        if pairs && session.way == Way::Internet {
            return Ok(Err(RejectReason::NotPaired));
        }
        let mut proof = None;
        if let Some(message) = &hello.digits_message {
            let us = &self.identity().fingerprint;
            let started = self.state().start_digits(&session.peer, us, message);
            let (attempt, answer) = match started {
                Ok(started) => started,
                Err(reason) => return Ok(Err(reason)),
            };
            frame::write(&mut session.send, Body::Challenge(answer)).await?;
            let Body::Confirm(client_proof) = frame::read(&mut session.recv).await? else {
                bail!("expected Confirm");
            };
            proof = Some((attempt, client_proof));
        }
        Ok(self.admit_guest(session, hello, proof))
    }

    fn admit_guest(
        &self,
        session: &Session,
        hello: Hello,
        digits: Option<(Attempt, Vec<u8>)>,
    ) -> Result<Welcome, RejectReason> {
        let mut state = self.state();
        let known = state.store.peers().get(&session.peer).cloned();
        let mut proof = None;
        if let Some((attempt, client_proof)) = digits {
            proof = Some(state.check_digits(&attempt, &client_proof)?);
        } else {
            let token = hello.pairing_token;
            let invited = token.is_some_and(|t| state.redeem_token(&t));
            if !invited && known.is_none() {
                return Err(RejectReason::NotPaired);
            }
        }
        let route = Route {
            connection: session.connection.clone(),
            instance: hello.instance,
            rank: (hello.generation, session.peer.clone()),
            allowed: Grants::default(),
            minor: hello.minor,
            way: session.way,
        };
        let addresses = known.map(|k| k.addresses).unwrap_or_default();
        let (os, kind) = (hello.os, hello.kind);
        match state.admit(&session.peer, route, &hello.name, os, kind, addresses) {
            Ok(true) => Ok(Welcome {
                name: self.name(),
                instance: self.instance(),
                proof,
                os: named::<DeviceOs>(OS).into(),
                kind: self.kind().into(),
                minor: PROTOCOL_MINOR,
            }),
            Ok(false) => Err(RejectReason::Superseded),
            Err(_) => Err(RejectReason::Internal),
        }
    }

    pub(crate) async fn dial(&self, how: How, addresses: Vec<SocketAddr>) -> Result<Peer> {
        let expected = match &how {
            How::Paired(host) | How::Token(host, _) => Expected::Device(host.clone()),
            How::Digits(_) => Expected::AnyoneBut(self.identity().fingerprint.clone()),
        };
        let (connection, address) = self.reach(expected, &addresses).await?;
        let greeting = self.greet(how, addresses, connection, address);
        let greeted = timeout(HANDSHAKE_TIMEOUT, greeting).await;
        greeted.unwrap_or_else(|_| Err(detailed(messages::CLOSED, "It stopped answering.")))
    }

    async fn greet(
        &self,
        how: How,
        addresses: Vec<SocketAddr>,
        connection: Connection,
        address: SocketAddr,
    ) -> Result<Peer> {
        let lost = |e: Error| detailed(messages::CLOSED, e);
        let us = &self.identity().fingerprint;
        let host = tls::peer_fingerprint(&connection).map_err(lost)?;
        let stream = connection.open_bi().await;
        let (mut send, mut recv) = stream.map_err(|e| lost(e.into()))?;
        let _ = send.set_priority(CONTROL_PRIORITY);
        let mut hello = Hello {
            version: PROTOCOL_VERSION,
            name: self.name(),
            instance: self.instance(),
            generation: self.state().next_generation(&host),
            os: named::<DeviceOs>(OS).into(),
            kind: self.kind().into(),
            minor: PROTOCOL_MINOR,
            ..Hello::default()
        };
        let mut pake = None;
        match &how {
            How::Paired(_) => {}
            How::Token(_, token) => hello.pairing_token = Some(token.clone()),
            How::Digits(digits) => {
                let (state, message) = pairing::start_client(digits, us, &host);
                pake = Some(state);
                hello.digits_message = Some(message);
            }
        }
        let generation = hello.generation;
        let hello = frame::write(&mut send, Body::Hello(hello)).await;
        hello.map_err(lost)?;
        let mut answer = frame::read(&mut recv).await.map_err(lost)?;
        let mut key = None;
        if let (Some(pake), Body::Challenge(message)) = (pake, &answer) {
            let secret = pake.finish(message).map_err(|e| lost(anyhow!("{e}")))?;
            let proof = Body::Confirm(pairing::prove(&secret, CLIENT_PROOF));
            frame::write(&mut send, proof).await.map_err(lost)?;
            key = Some(secret);
            answer = frame::read(&mut recv).await.map_err(lost)?;
        }
        let welcome = match answer {
            Body::Welcome(welcome) => welcome,
            Body::Reject(reason) => {
                let reason = RejectReason::try_from(reason).unwrap_or(RejectReason::Internal);
                let current = self.state().peer(&host).filter(|p| p.connected);
                return match current {
                    Some(peer) if reason == RejectReason::Superseded => Ok(peer),
                    _ => Err(explain(reason, &how)),
                };
            }
            _ => bail!(detailed(messages::CLOSED, "It sent an unexpected answer.")),
        };
        if let How::Digits(_) = how {
            // Until here the host could be anyone.
            let proof = welcome.proof.unwrap_or_default();
            let proven = key.is_some_and(|key| pairing::proves(&key, HOST_PROOF, &proof));
            ensure!(proven, messages::WRONG_DIGITS);
        }
        let way = lan::way(address.ip());
        let route = Route {
            connection: connection.clone(),
            instance: welcome.instance,
            rank: (generation, us.clone()),
            allowed: Grants::default(),
            minor: welcome.minor,
            way,
        };
        let peer = {
            let mut state = self.state();
            let known = state.store.peers().get(&host).cloned();
            // `forget` may have run while we were waiting for the answer.
            if matches!(how, How::Paired(_)) && known.is_none() {
                bail!(messages::NOT_PAIRED);
            }
            let known = known.as_ref();
            // Only addresses from the QR code or that proved themselves are worth keeping.
            let old = match how {
                How::Token(..) => addresses,
                _ => known.map(|k| k.addresses.clone()).unwrap_or_default(),
            };
            let elsewhere = known.is_some_and(|k| k.elsewhere.contains(&address));
            let mut keep = if elsewhere { Vec::new() } else { vec![address] };
            for mut other in old {
                if elsewhere {
                    // It has a port of its own, which says nothing about the others.
                    keep.push(other);
                    continue;
                }
                // A host has one port for all its addresses, and it may have moved.
                other.set_port(address.port());
                if !keep.contains(&other) {
                    keep.push(other);
                }
            }
            keep.truncate(MAX_STORED_ADDRESSES);
            let admitted = state.admit(&host, route, &welcome.name, welcome.os, welcome.kind, keep);
            let admitted = admitted.map_err(lost)?;
            if !admitted {
                state.retire(&host, connection.clone());
            }
            state.peer(&host).context(messages::CLOSED)?
        };
        // Even a link on its way out has to run: dropping its streams would end it too early.
        let session = Session {
            peer: host,
            way,
            connection,
            send,
            recv,
        };
        let node = self.clone();
        tokio::spawn(async move { node.run(session, None).await });
        Ok(peer)
    }

    async fn run(&self, session: Session, first: Option<Body>) {
        let Session {
            peer,
            way,
            connection,
            send,
            mut recv,
        } = session;
        let send = tokio::sync::Mutex::new(send);
        let sent = Mutex::new((0, Instant::now()));

        let pings = async {
            if let Some(first) = first {
                frame::write(&mut *send.lock().await, first).await?;
            }
            let mut ticks = interval(PING_INTERVAL);
            ticks.set_missed_tick_behavior(MissedTickBehavior::Delay);
            let mut number = 0;
            let mut grants = self.watch_grants(&peer);
            grants.mark_changed();
            let mut name = self.watch_name();
            let mut outside = self.outside().subscribe();
            outside.mark_changed();
            let link = self.link(&peer);
            let knows = link.is_some_and(|link| link.minor >= 3);
            loop {
                tokio::select! {
                    _ = ticks.tick() => {
                        number += 1;
                        let mut send = send.lock().await;
                        *sent.lock().unwrap() = (number, Instant::now());
                        frame::write(&mut *send, Body::Ping(number)).await?;
                    }
                    changed = grants.changed() => {
                        if changed.is_err() {
                            break anyhow::Ok(());
                        }
                        let now = *grants.borrow();
                        frame::write(&mut *send.lock().await, Body::Allowed(now)).await?;
                    }
                    Ok(()) = outside.changed(), if knows => {
                        outside.mark_unchanged();
                        let addresses = self.elsewhere();
                        let cable = way == Way::Cable;
                        let now = Body::Reach(Reach { addresses, cable });
                        frame::write(&mut *send.lock().await, now).await?;
                    }
                    Ok(()) = name.changed() => {
                        let now = name.borrow_and_update().clone();
                        frame::write(&mut *send.lock().await, Body::Renamed(now)).await?;
                    }
                }
            }
        };
        let replies = async {
            loop {
                match frame::read(&mut recv).await? {
                    Body::Ping(n) => frame::write(&mut *send.lock().await, Body::Pong(n)).await?,
                    Body::Pong(n) => {
                        let (number, at) = *sent.lock().unwrap();
                        let state = self.state();
                        // A late or made-up answer says nothing about the round trip.
                        if n == number && state.is_current(&peer, &connection) {
                            state.emit(Event::Rtt {
                                fingerprint: peer.clone(),
                                micros: at.elapsed().as_micros().try_into().unwrap_or(u32::MAX),
                            });
                        }
                    }
                    Body::Allowed(now) => self.state().set_allowed(&peer, &connection, now),
                    Body::Reach(now) => self.state().set_reach(&peer, &connection, &now),
                    Body::Renamed(name) => self.state().set_name(&peer, &connection, &name),
                    _ => break anyhow::Ok(()),
                }
            }
        };
        let streams = async {
            while let Ok(stream) = connection.accept_uni().await {
                tokio::spawn(self.clone().hand_over(peer.clone(), stream));
            }
        };
        // Never the control stream: `authorize` took that one, and only hosts get one.
        let bi_streams = async {
            while let Ok((send, recv)) = connection.accept_bi().await {
                tokio::spawn(self.clone().hand_over_bi(peer.clone(), send, recv));
            }
        };
        let packets = async {
            while let Ok(packet) = connection.read_datagram().await {
                let handler = self.state().on_packet.clone();
                if let (Some(handler), Some((kind, data))) = (handler, packet.split_first()) {
                    handler(&peer, *kind, data);
                }
            }
        };
        tokio::select! {
            _ = pings => {}
            _ = replies => {}
            () = streams => {}
            () = bi_streams => {}
            () = packets => {}
        }
        let gone = connection.close_reason();
        let lost = matches!(
            gone,
            Some(ConnectionError::TimedOut | ConnectionError::Reset)
        );
        connection.close(0u32.into(), b"session ended");
        let mut state = self.state();
        if state.is_current(&peer, &connection) {
            state.end(&peer, "session ended", lost);
        }
    }
}

impl Node {
    async fn hand_over(self, peer: String, mut stream: RecvStream) {
        if let Ok(kind) = stream.read_u8().await {
            let handler = self.state().on_stream.clone();
            if let Some(handler) = handler {
                handler(peer, kind, stream);
            }
        }
    }

    async fn hand_over_bi(self, peer: String, send: SendStream, mut recv: RecvStream) {
        if let Ok(kind) = recv.read_u8().await {
            let handler = self.state().on_bi_stream.clone();
            if let Some(handler) = handler {
                handler(peer, kind, send, recv);
            }
        }
    }
}

fn explain(reason: RejectReason, how: &How) -> Error {
    let sentence = match (reason, how) {
        (RejectReason::VersionMismatch, _) => messages::VERSION_MISMATCH,
        (RejectReason::NotPaired, How::Paired(_)) => messages::FORGOTTEN,
        (RejectReason::NotPaired, _) => messages::CODE_EXPIRED,
        (RejectReason::WrongDigits, _) => messages::WRONG_DIGITS,
        (RejectReason::DigitsLocked, _) => messages::DIGITS_LOCKED,
        (RejectReason::Internal | RejectReason::Superseded, _) => messages::REFUSED,
    };
    anyhow!(sentence)
}
