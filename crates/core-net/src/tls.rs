//! Mutual TLS 1.3 between self-signed certificates: the fingerprint is the identity, not the CA.
use crate::{hex, identity::Identity, messages};
use anyhow::{Context, Result};
use quinn::congestion::{Controller, ControllerFactory, Cubic, CubicConfig};
use quinn::crypto::rustls::{QuicClientConfig, QuicServerConfig};
use quinn::{Connection, IdleTimeout, TransportConfig, VarInt};
use quinn_proto::RttEstimator;
use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::crypto::{CryptoProvider, verify_tls13_signature};
use rustls::pki_types::{CertificateDer, ServerName, UnixTime};
use rustls::server::danger::{ClientCertVerified, ClientCertVerifier};
use rustls::version::TLS13;
use rustls::{DigitallySignedStruct, DistinguishedName, Error, SignatureScheme};
use std::any::Any;
use std::sync::Arc;
use std::time::{Duration, Instant};

pub const ALPN: &[u8] = b"zerolink/1";

// Deprecated only for lacking post-quantum key exchange. The alternative, aws-lc, is a large C
// library to cross-compile for every platform.
#[allow(deprecated)]
pub fn provider() -> CryptoProvider {
    rustls::crypto::ring::default_provider()
}

pub fn fingerprint(cert: &[u8]) -> String {
    hex(ring::digest::digest(&ring::digest::SHA256, cert).as_ref())
}

pub fn peer_fingerprint(connection: &Connection) -> Result<String> {
    let identity = connection.peer_identity().context("no certificate")?;
    let chain = identity.downcast_ref::<Vec<CertificateDer>>();
    let cert = chain.and_then(|c| c.first()).context("no certificate")?;
    Ok(fingerprint(cert))
}

pub fn client_config(identity: &Identity, server: Expected) -> Result<quinn::ClientConfig> {
    let (chain, key) = identity.tls();
    let mut tls = rustls::ClientConfig::builder_with_provider(provider().into())
        .with_protocol_versions(&[&TLS13])?
        .dangerous()
        .with_custom_certificate_verifier(Arc::new(server))
        .with_client_auth_cert(chain, key)?;
    tls.alpn_protocols = vec![ALPN.into()];
    let mut config = quinn::ClientConfig::new(Arc::new(QuicClientConfig::try_from(tls)?));
    config.transport_config(transport(0));
    Ok(config)
}

pub fn server_config(identity: &Identity) -> Result<quinn::ServerConfig> {
    let (chain, key) = identity.tls();
    let mut tls = rustls::ServerConfig::builder_with_provider(provider().into())
        .with_protocol_versions(&[&TLS13])?
        .with_client_cert_verifier(Arc::new(AnyClient))
        .with_single_cert(chain, key)?;
    tls.alpn_protocols = vec![ALPN.into()];
    // No resumption: every connection proves again that the client holds its key.
    tls.send_tls13_tickets = 0;
    let tls = QuicServerConfig::try_from(tls)?;
    let mut config = quinn::ServerConfig::with_crypto(Arc::new(tls));
    config.transport_config(transport(1));
    Ok(config)
}

/// quinn's defaults fit video on a LAN: MTU discovery is on, a stream may have 1.25 MB in flight
/// (100 Mbit/s at 20 ms needs 0.25 MB), and it has Cubic. Its BBR is marked experimental and may
/// cut sending to a few packets for 200 ms every 10 s, which would freeze the picture.
///
/// The other side can open nothing but the control stream until `State::admit` lets it.
fn transport(control_streams: u32) -> Arc<TransportConfig> {
    let mut transport = TransportConfig::default();
    transport
        .keep_alive_interval(Some(Duration::from_secs(1)))
        .max_idle_timeout(Some(IdleTimeout::from(VarInt::from_u32(4_000))))
        .max_concurrent_bidi_streams(control_streams.into())
        .max_concurrent_uni_streams(0u32.into())
        // Packets are worth nothing when they are late, so newer ones replace what waits.
        .datagram_send_buffer_size(4 << 10)
        .datagram_receive_buffer_size(Some(64 << 10))
        .congestion_controller_factory(Arc::new(Windows));
    transport.into()
}

/// Makes a `Window` for each way through the network.
struct Windows;

impl ControllerFactory for Windows {
    fn build(self: Arc<Self>, now: Instant, mtu: u16) -> Box<dyn Controller> {
        Box::new(Window {
            cubic: Cubic::new(Arc::new(CubicConfig::default()), now, mtu),
            near: false,
        })
    }
}

/// Cubic takes every loss for a full line and ends at two packets for each round trip. Over Wi-Fi
/// packets get lost for other reasons, so to a device nearby this many bytes may always be on
/// their way: one or two frames of video. Further away a loss does mean a full line.
#[derive(Clone)]
struct Window {
    cubic: Cubic,
    near: bool,
}

const LEAST_NEARBY: u64 = 64 << 10;
/// The shortest round trip so far, so a bad spell makes nobody distant.
const NEARBY: Duration = Duration::from_millis(20);

impl Controller for Window {
    fn on_ack(
        &mut self,
        now: Instant,
        sent: Instant,
        bytes: u64,
        app_limited: bool,
        rtt: &RttEstimator,
    ) {
        self.near = rtt.min() < NEARBY;
        self.cubic.on_ack(now, sent, bytes, app_limited, rtt);
    }

    fn on_congestion_event(&mut self, now: Instant, sent: Instant, persistent: bool, lost: u64) {
        self.cubic.on_congestion_event(now, sent, persistent, lost);
    }

    fn on_mtu_update(&mut self, mtu: u16) {
        self.cubic.on_mtu_update(mtu);
    }

    fn window(&self) -> u64 {
        let least = if self.near { LEAST_NEARBY } else { 0 };
        self.cubic.window().max(least)
    }

    fn clone_box(&self) -> Box<dyn Controller> {
        Box::new(self.clone())
    }

    fn initial_window(&self) -> u64 {
        self.cubic.initial_window()
    }

    fn into_any(self: Box<Self>) -> Box<dyn Any> {
        self
    }
}

/// Which server certificate to accept, whatever its name, issuer or dates say.
#[derive(Debug)]
pub enum Expected {
    Device(String),
    /// For pairing by digits, where SPAKE2 proves the server afterwards. Holds our own
    /// fingerprint, because an address may lead back to us.
    AnyoneBut(String),
}

impl ServerCertVerifier for Expected {
    fn verify_server_cert(
        &self,
        cert: &CertificateDer,
        _: &[CertificateDer],
        _: &ServerName,
        _: &[u8],
        _: UnixTime,
    ) -> Result<ServerCertVerified, Error> {
        let actual = fingerprint(cert);
        match self {
            Self::Device(expected) if actual != *expected => {
                Err(Error::General(messages::WRONG_DEVICE.into()))
            }
            Self::AnyoneBut(us) if actual == *us => {
                Err(Error::General(messages::OWN_DEVICE.into()))
            }
            _ => Ok(ServerCertVerified::assertion()),
        }
    }

    fn verify_tls12_signature(
        &self,
        _: &[u8],
        _: &CertificateDer,
        _: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, Error> {
        Err(Error::General("TLS 1.2 is not allowed".into()))
    }

    fn verify_tls13_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer,
        signature: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, Error> {
        verify_signature(message, cert, signature)
    }

    fn supported_verify_schemes(&self) -> Vec<SignatureScheme> {
        vec![SignatureScheme::ED25519]
    }
}

/// Lets any client prove it holds its key. Whether it may stay is decided after `Hello`,
/// because an unknown client is how pairing starts.
#[derive(Debug)]
pub struct AnyClient;

impl ClientCertVerifier for AnyClient {
    fn root_hint_subjects(&self) -> &[DistinguishedName] {
        &[]
    }

    fn verify_client_cert(
        &self,
        _: &CertificateDer,
        _: &[CertificateDer],
        _: UnixTime,
    ) -> Result<ClientCertVerified, Error> {
        Ok(ClientCertVerified::assertion())
    }

    fn verify_tls12_signature(
        &self,
        _: &[u8],
        _: &CertificateDer,
        _: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, Error> {
        Err(Error::General("TLS 1.2 is not allowed".into()))
    }

    fn verify_tls13_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer,
        signature: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, Error> {
        verify_signature(message, cert, signature)
    }

    fn supported_verify_schemes(&self) -> Vec<SignatureScheme> {
        vec![SignatureScheme::ED25519]
    }
}

fn verify_signature(
    message: &[u8],
    cert: &CertificateDer,
    signature: &DigitallySignedStruct,
) -> Result<HandshakeSignatureValid, Error> {
    let algorithms = provider().signature_verification_algorithms;
    verify_tls13_signature(message, cert, signature, &algorithms)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn losses_nearby_leave_room_for_a_frame() {
        let now = Instant::now();
        let mut window = Window {
            cubic: Cubic::new(Arc::new(CubicConfig::default()), now, 1200),
            near: false,
        };
        window.on_congestion_event(now, now, true, 1200);
        assert!(window.window() < LEAST_NEARBY);
        window.near = true;
        assert_eq!(window.window(), LEAST_NEARBY);
        assert_eq!(window.clone_box().window(), LEAST_NEARBY);
    }
}
