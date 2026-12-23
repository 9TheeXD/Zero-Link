use crate::messages::{BAD_CODE, detailed};
use crate::{clean_name, is_hex};
use anyhow::{Context, Result, ensure};
use percent_encoding::{AsciiSet, NON_ALPHANUMERIC, percent_decode_str, utf8_percent_encode};
use std::net::IpAddr;

/// A page that opens the app, `docs/pair/index.html`, since many scanners open nothing but web links.
/// Browsers keep what follows the `#` to themselves. LINE shows the page in a real browser when asked.
const PAGE: &str = "https://zerolink.yumistack.net/pair/?openExternalBrowser=1#";
/// Where that page was up to version 0.0.1.
const OLD_PAGE: &str = "https://9theexd.github.io/Zero-Link/pair/?openExternalBrowser=1#";
/// What the page opens.
const APP: &str = "zerolink://pair?";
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

impl PairingUri {
    pub fn build(&self) -> String {
        let hosts: Vec<_> = self.hosts.iter().map(IpAddr::to_string).collect();
        format!(
            "{PAGE}h={}&p={}&f={}&t={}&n={}",
            hosts.join(","),
            self.port,
            self.fingerprint,
            self.token,
            utf8_percent_encode(&self.name, ESCAPED)
        )
    }

    pub fn parse(uri: &str) -> Result<Self> {
        Self::parse_strict(uri).map_err(|e| detailed(BAD_CODE, e))
    }

    fn parse_strict(uri: &str) -> Result<Self> {
        ensure!(uri.len() <= MAX_LEN, "too long");
        let query = [PAGE, OLD_PAGE, APP]
            .iter()
            .find_map(|start| uri.strip_prefix(start));
        let query = query.context("wrong scheme")?;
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
