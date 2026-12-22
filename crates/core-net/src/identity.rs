use crate::{file, tls};
use anyhow::{Context, Result, ensure};
use rustls::pki_types::{CertificateDer, PrivateKeyDer, PrivatePkcs8KeyDer};
use rustls::sign::CertifiedKey;
use serde::{Deserialize, Serialize};
use std::path::Path;

/// This device's certificate and key. The certificate's SHA-256 is how paired devices know us.
#[derive(Serialize, Deserialize)]
pub struct Identity {
    pub fingerprint: String,
    cert: Vec<u8>,
    key: Vec<u8>,
}

impl Identity {
    /// Creates the identity on first use only: a new one would silently break every pairing.
    pub fn load_or_create(dir: &Path) -> Result<Self> {
        let path = dir.join("identity.json");
        let identity = match file::read(&path)? {
            Some(identity) => identity,
            None => {
                let identity = Self::generate()?;
                file::write(&path, &identity)?;
                identity
            }
        };
        identity
            .check()
            .with_context(|| format!("{} is corrupt", path.display()))?;
        Ok(identity)
    }

    fn generate() -> Result<Self> {
        let key = rcgen::KeyPair::generate_for(&rcgen::PKCS_ED25519)?;
        let cert = rcgen::CertificateParams::default().self_signed(&key)?;
        Ok(Self {
            fingerprint: tls::fingerprint(cert.der()),
            cert: cert.der().to_vec(),
            key: key.serialize_der(),
        })
    }

    fn check(&self) -> Result<()> {
        let matches = tls::fingerprint(&self.cert) == self.fingerprint;
        ensure!(matches, "the certificate does not match its fingerprint");
        let (chain, key) = self.tls();
        CertifiedKey::from_der(chain, key, &tls::provider())?;
        Ok(())
    }

    pub fn tls(&self) -> (Vec<CertificateDer<'static>>, PrivateKeyDer<'static>) {
        let key = PrivatePkcs8KeyDer::from(self.key.clone());
        (vec![self.cert.clone().into()], key.into())
    }
}
