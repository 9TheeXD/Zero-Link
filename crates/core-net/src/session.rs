//! The life of one connection: dial or accept, `Hello` and its answer, then pings until it ends.
use crate::node::{Event, Node, Peer, bind, endpoint};
use crate::{clean_name, frame, tls};
use anyhow::{Result, anyhow, bail};
use core_proto::{Body, Hello, PROTOCOL_VERSION, RejectReason, Welcome};
use quinn::{Connection, ConnectionError, Endpoint, Incoming, RecvStream, SendStream};
use std::collections::BTreeSet;
use std::net::SocketAddr;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::sync::Semaphore;
use tokio::task::JoinSet;
use tokio::time::{MissedTickBehavior, interval, timeout};

const HANDSHAKE_TIMEOUT: Duration = Duration::from_secs(5);
// shortcut: one cap for the whole LAN, so a flooder can block logins; cap per address before
// opening this to the internet.
const MAX_UNAUTHENTICATED: usize = 32;
const MAX_CANDIDATES: usize = 16;
const MAX_STORED_ADDRESSES: usize = 8;
const PING_INTERVAL: Duration = Duration::from_secs(1);
const NO_ANSWER: &str =
    "No answer. Check that both devices are on the same network and Zero-Link is open on the PC";

struct Session {
    peer: String,
    connection: Connection,
    send: SendStream,
    recv: RecvStream,
}

impl Node {
    pub(crate) async fn accept_peers(self, endpoint: Endpoint) {
        let slots = Arc::new(Semaphore::new(MAX_UNAUTHENTICATED));
        while let Some(incoming) = endpoint.accept().await {
            let Ok(slot) = slots.clone().try_acquire_owned() else {
                incoming.refuse();
                continue;
            };
            let node = self.clone();
            tokio::spawn(async move {
                let session = timeout(HANDSHAKE_TIMEOUT, node.authorize(incoming)).await;
                drop(slot);
                if let Ok(Ok(session)) = session {
                    let name = node.name().into();
                    node.run(session, Some(Body::Welcome(Welcome { name })))
                        .await;
                }
            });
        }
    }

    /// Nothing but the `Hello` is read from a peer that has not passed this.
    async fn authorize(&self, incoming: Incoming) -> Result<Session> {
        let connection = incoming.await?;
        let peer = tls::peer_fingerprint(&connection)?;
        let (mut send, mut recv) = connection.accept_bi().await?;
        let Body::Hello(hello) = frame::read(&mut recv).await? else {
            bail!("expected Hello");
        };
        if let Err(reason) = self.admit_guest(&connection, &peer, hello) {
            frame::write(&mut send, Body::Reject(reason.into())).await?;
            // Closing now could overtake the answer. The client closes once it has read it.
            let _ = timeout(Duration::from_secs(1), connection.closed()).await;
            connection.close(0u32.into(), b"rejected");
            bail!("rejected: {reason:?}");
        }
        Ok(Session {
            peer,
            connection,
            send,
            recv,
        })
    }

    fn admit_guest(
        &self,
        connection: &Connection,
        fingerprint: &str,
        hello: Hello,
    ) -> Result<(), RejectReason> {
        if hello.version != PROTOCOL_VERSION {
            return Err(RejectReason::VersionMismatch);
        }
        let mut state = self.state();
        let token = hello.pairing_token;
        let invited = token.is_some_and(|t| state.redeem(&t, Instant::now()));
        let known = state.store.peers().get(fingerprint).cloned();
        if !invited && known.is_none() {
            return Err(RejectReason::NotPaired);
        }
        let peer = Peer {
            fingerprint: fingerprint.into(),
            name: clean_name(&hello.name),
        };
        let addresses = known.map(|k| k.addresses).unwrap_or_default();
        let admitted = state.admit(connection, &peer, addresses);
        admitted.map_err(|_| RejectReason::Internal)
    }

    /// Connects to whichever address answers first and proves to be `fingerprint`.
    pub(crate) async fn dial(
        &self,
        fingerprint: &str,
        addresses: Vec<SocketAddr>,
        token: Option<String>,
    ) -> Result<Peer> {
        let mut failure = None;
        let attempt = self.dial_any(fingerprint, addresses, token, &mut failure);
        match timeout(HANDSHAKE_TIMEOUT, attempt).await {
            Ok(result) => result,
            Err(_) => Err(failure.unwrap_or(anyhow!(NO_ANSWER))),
        }
    }

    async fn dial_any(
        &self,
        fingerprint: &str,
        addresses: Vec<SocketAddr>,
        token: Option<String>,
        failure: &mut Option<anyhow::Error>,
    ) -> Result<Peer> {
        let config = tls::client_config(self.identity(), fingerprint)?;
        // A fresh socket each time, because phones invalidate old ones when the network changes.
        let endpoint = endpoint(bind(0)?, None)?;
        let mut seen = BTreeSet::new();
        let fresh = addresses.iter().filter(|a| seen.insert(**a));
        let mut attempts = JoinSet::new();
        for address in fresh.take(MAX_CANDIDATES).copied() {
            let connecting = endpoint.connect_with(config.clone(), address, "zerolink");
            attempts.spawn(async move { anyhow::Ok((connecting?.await?, address)) });
        }
        let (connection, address) = loop {
            match attempts.join_next().await {
                Some(Ok(Ok(winner))) => break winner,
                Some(Ok(Err(e))) => {
                    let e = readable(e);
                    if failure.is_none() || e.to_string() == tls::WRONG_PEER {
                        *failure = Some(e);
                    }
                }
                Some(Err(e)) => return Err(e.into()),
                None => return Err(failure.take().unwrap_or(anyhow!(NO_ANSWER))),
            }
        };
        drop(attempts);

        let pairing = token.is_some();
        let (mut send, mut recv) = connection.open_bi().await.map_err(|e| readable(e.into()))?;
        let hello = Hello {
            version: PROTOCOL_VERSION,
            name: self.name().into(),
            pairing_token: token,
        };
        frame::write(&mut send, Body::Hello(hello)).await?;
        let name = match frame::read(&mut recv).await {
            Ok(Body::Welcome(welcome)) => clean_name(&welcome.name),
            Ok(Body::Reject(reason)) => bail!(explain(reason, pairing)),
            Ok(_) => bail!("The other device sent an unexpected answer"),
            Err(e) => return Err(e.context("The other device closed the connection")),
        };
        let peer = Peer {
            fingerprint: fingerprint.into(),
            name,
        };
        {
            let mut state = self.state();
            let known = state.store.peers().get(fingerprint).cloned();
            // `forget` may have run while we were waiting for the answer.
            if !pairing && known.is_none() {
                bail!("This device is not paired");
            }
            // Only addresses from the QR code or that proved themselves are worth keeping.
            let mut keep = vec![address];
            let old = if pairing {
                addresses
            } else {
                known.map(|k| k.addresses).unwrap_or_default()
            };
            keep.extend(old.into_iter().filter(|a| *a != address));
            keep.truncate(MAX_STORED_ADDRESSES);
            state.admit(&connection, &peer, keep)?;
        }
        let session = Session {
            peer: peer.fingerprint.clone(),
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
            for number in 1u64.. {
                ticks.tick().await;
                let mut send = send.lock().await;
                *sent.lock().unwrap() = (number, Instant::now());
                frame::write(&mut *send, Body::Ping(number)).await?;
            }
            anyhow::Ok(())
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
                    _ => break anyhow::Ok(()),
                }
            }
        };
        tokio::select! {
            _ = pings => {}
            _ = replies => {}
        }
        connection.close(0u32.into(), b"session ended");
        let mut state = self.state();
        if state.is_current(&peer, &connection) {
            state.end(&peer, "session ended");
        }
    }
}

fn explain(reason: i32, pairing: bool) -> &'static str {
    match RejectReason::try_from(reason) {
        Ok(RejectReason::VersionMismatch) => {
            "The two devices run incompatible versions of Zero-Link. Update both"
        }
        Ok(RejectReason::NotPaired) if pairing => {
            "This code was already used or has expired. Show a new one on the PC"
        }
        Ok(RejectReason::NotPaired) => "The PC no longer knows this device. Pair again",
        _ => "The PC could not accept the connection",
    }
}

fn readable(error: anyhow::Error) -> anyhow::Error {
    match error.downcast_ref() {
        Some(ConnectionError::TransportError(e)) if e.reason.contains(tls::WRONG_PEER) => {
            anyhow!(tls::WRONG_PEER)
        }
        Some(ConnectionError::TimedOut) => anyhow!(NO_ANSWER),
        _ => anyhow!("Could not connect: {error:#}"),
    }
}
