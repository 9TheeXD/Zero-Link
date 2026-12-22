use crate::{clean_name, hex, is_hex};
use anyhow::{Context, Result, ensure};
use percent_encoding::{AsciiSet, NON_ALPHANUMERIC, percent_decode_str, utf8_percent_encode};
use std::net::IpAddr;

const PREFIX: &str = "zerolink://pair?";
const MAX_LEN: usize = 2048;
const KEYS: [&str; 5] = ["h", "p", "f", "t", "n"];
/// Everything a query value may not hold as is. `:` may, which keeps IPv6 short in the QR code.
const ESCAPED: &AsciiSet = &NON_ALPHANUMERIC
    .remove(b'-')
    .remove(b'.')
    .remove(b'_')
    .remove(b'~')
    .remove(b':');

/// What the QR code carries. The token is a secret until it is used or expires.
#[derive(Debug, PartialEq)]
pub struct PairingUri {
    pub hosts: Vec<IpAddr>,
    pub port: u16,
    pub fingerprint: String,
    pub token: String,
    pub name: String,
}

pub fn new_token() -> Result<String> {
    let mut bytes = [0; 16];
    let random = ring::rand::SystemRandom::new();
    ring::rand::SecureRandom::fill(&random, &mut bytes)
        .ok()
        .context("The system has no secure random numbers")?;
    Ok(hex(&bytes))
}

impl PairingUri {
    pub fn build(&self) -> String {
        let hosts: Vec<_> = self.hosts.iter().map(IpAddr::to_string).collect();
        format!(
            "{PREFIX}h={}&p={}&f={}&t={}&n={}",
            hosts.join(","),
            self.port,
            self.fingerprint,
            self.token,
            utf8_percent_encode(&self.name, ESCAPED)
        )
    }

    pub fn parse(uri: &str) -> Result<Self> {
        Self::parse_strict(uri).context("This is not a valid Zero-Link pairing code")
    }

    fn parse_strict(uri: &str) -> Result<Self> {
        ensure!(uri.len() <= MAX_LEN, "too long");
        let query = uri.strip_prefix(PREFIX).context("wrong scheme")?;
        let mut values = KEYS.map(|_| None);
        for pair in query.split('&') {
            let (key, value) = pair.split_once('=').context("parameter without a value")?;
            let index = KEYS.iter().position(|k| *k == key);
            let slot = &mut values[index.context("unknown parameter")?];
            ensure!(slot.is_none(), "parameter given twice");
            *slot = Some(percent_decode_str(value).decode_utf8()?);
        }
        let [
            Some(hosts),
            Some(port),
            Some(fingerprint),
            Some(token),
            Some(name),
        ] = values
        else {
            anyhow::bail!("missing parameter");
        };
        let port = port.parse()?;
        ensure!(port != 0, "bad port");
        ensure!(is_hex(&fingerprint, 64), "bad fingerprint");
        ensure!(is_hex(&token, 32), "bad token");
        Ok(Self {
            hosts: hosts.split(',').map(str::parse).collect::<Result<_, _>>()?,
            port,
            fingerprint: fingerprint.into(),
            token: token.into(),
            name: clean_name(&name),
        })
    }
}
