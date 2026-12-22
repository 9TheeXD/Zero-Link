//! Pairing codes: the QR token and the six digits, and SPAKE2 for the digits.
use crate::hex;
use crate::node::{Event, State};
use anyhow::{Context, Result};
use core_proto::RejectReason;
use ring::hmac;
use spake2::{Ed25519Group, Identity, Password, Spake2};
use std::time::{Duration, Instant};
use subtle::ConstantTimeEq;

const LIFETIME: Duration = Duration::from_secs(5 * 60);
const MAX_WRONG_TRIES: u8 = 3;
pub const CLIENT_PROOF: &[u8] = b"zerolink digits client proof";
pub const HOST_PROOF: &[u8] = b"zerolink digits host proof";

pub struct PairingCode {
    pub uri: String,
    /// `None` while locked after too many wrong tries.
    pub digits: Option<String>,
}

/// The one valid code. Using the token or the digits spends both.
pub(crate) struct Code {
    pub(crate) token: String,
    pub(crate) digits: Option<String>,
    pub(crate) expires: Instant,
}

/// A client's try at the digits, between our SPAKE2 answer and its proof.
pub(crate) struct Attempt {
    token: String,
    key: Vec<u8>,
}

impl State {
    pub(crate) fn renew_code(&mut self, by_user: bool) -> Result<&Code> {
        if by_user {
            self.wrong_tries = 0;
        }
        let unlocked = self.wrong_tries < MAX_WRONG_TRIES;
        Ok(self.code.insert(Code {
            token: hex(&random::<16>()?),
            digits: unlocked.then(random_digits).transpose()?,
            expires: Instant::now() + LIFETIME,
        }))
    }

    /// True once per token, and only before it expires.
    pub(crate) fn redeem_token(&mut self, token: &str) -> bool {
        let valid = self.code.as_ref().is_some_and(|code| {
            Instant::now() < code.expires && code.token.as_bytes().ct_eq(token.as_bytes()).into()
        });
        if valid {
            self.spend_code();
        }
        valid
    }

    /// Our answer tells the client nothing about the digits: SPAKE2 blinds it, and only
    /// `check_digits` ever says whether a guess was right.
    pub(crate) fn start_digits(
        &self,
        client: &str,
        host: &str,
        message: &[u8],
    ) -> Result<(Attempt, Vec<u8>), RejectReason> {
        let (token, digits) = self.valid_digits()?;
        let (pake, answer) = Spake2::<Ed25519Group>::start_b(
            &Password::new(digits),
            &party("client", client),
            &party("host", host),
        );
        let key = pake.finish(message).map_err(|_| RejectReason::Internal)?;
        let token = token.into();
        Ok((Attempt { token, key }, answer))
    }

    /// The only place a guess is judged, and it counts under the same lock. So parallel attempts
    /// get no more than `MAX_WRONG_TRIES` guesses between them until the user unlocks.
    pub(crate) fn check_digits(
        &mut self,
        attempt: &Attempt,
        proof: &[u8],
    ) -> Result<Vec<u8>, RejectReason> {
        let (token, _) = self.valid_digits()?;
        if token != attempt.token {
            return Err(RejectReason::NotPaired);
        }
        if proves(&attempt.key, CLIENT_PROOF, proof) {
            self.spend_code();
            return Ok(prove(&attempt.key, HOST_PROOF));
        }
        self.wrong_tries += 1;
        if self.wrong_tries < MAX_WRONG_TRIES {
            return Err(RejectReason::WrongDigits);
        }
        if let Some(code) = &mut self.code {
            code.digits = None;
        }
        self.emit(Event::CodeLocked);
        Err(RejectReason::DigitsLocked)
    }

    fn valid_digits(&self) -> Result<(&str, &str), RejectReason> {
        if self.wrong_tries >= MAX_WRONG_TRIES {
            return Err(RejectReason::DigitsLocked);
        }
        let code = self.code.as_ref().filter(|c| Instant::now() < c.expires);
        let code = code.ok_or(RejectReason::NotPaired)?;
        let digits = code.digits.as_ref().ok_or(RejectReason::NotPaired)?;
        Ok((&code.token, digits))
    }

    fn spend_code(&mut self) {
        self.code = None;
        self.emit(Event::CodeUsed);
    }
}

pub fn start_client(digits: &str, client: &str, host: &str) -> (Spake2<Ed25519Group>, Vec<u8>) {
    Spake2::start_a(
        &Password::new(digits),
        &party("client", client),
        &party("host", host),
    )
}

/// Binds the key to the certificates each side really sees, which is what stops a man in the
/// middle from passing the messages on.
fn party(role: &str, fingerprint: &str) -> Identity {
    Identity::new(format!("zerolink digits {role} {fingerprint}").as_bytes())
}

pub fn prove(key: &[u8], label: &[u8]) -> Vec<u8> {
    let key = hmac::Key::new(hmac::HMAC_SHA256, key);
    hmac::sign(&key, label).as_ref().to_vec()
}

/// Constant time.
pub fn proves(key: &[u8], label: &[u8], proof: &[u8]) -> bool {
    hmac::verify(&hmac::Key::new(hmac::HMAC_SHA256, key), label, proof).is_ok()
}

pub fn random<const N: usize>() -> Result<[u8; N]> {
    let mut bytes = [0; N];
    let random = ring::rand::SystemRandom::new();
    let filled = ring::rand::SecureRandom::fill(&random, &mut bytes).ok();
    filled.context("The system has no secure random numbers")?;
    Ok(bytes)
}

fn random_digits() -> Result<String> {
    loop {
        let number = u32::from_be_bytes(random()?);
        // Above the last whole million, low numbers would come up more often.
        if number < u32::MAX / 1_000_000 * 1_000_000 {
            return Ok(format!("{:06}", number % 1_000_000));
        }
    }
}
