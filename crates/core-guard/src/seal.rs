//! Input that only a paired device can write and only the helper can read, whoever carries it.
//!
//! The helper offers a new key for every connection. The device answers with one of its own and signs
//! both with the key of its certificate, whose SHA-256 the helper has on its list. So an old answer, or
//! one for another computer, is worth nothing.
use anyhow::{Context, Result, anyhow, ensure};
use core_input::Input;
use ring::aead::{Aad, CHACHA20_POLY1305, LessSafeKey, NONCE_LEN, Nonce, UnboundKey};
use ring::agreement::{EphemeralPrivateKey, UnparsedPublicKey, X25519, agree_ephemeral};
use ring::rand::SystemRandom;
use ring::{digest, hkdf, signature};

/// Of a key offered by either side.
pub const OFFER: usize = 32;
/// More than any `Hello` or sealed `Order`.
pub const MAX: usize = 8 << 10;
const SIGNATURE: usize = 64;
/// What stands before an Ed25519 key in a certificate.
const ED25519: [u8; 12] = [
    0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00,
];

/// What the device asks for.
#[derive(Clone, Debug, PartialEq)]
pub struct Order {
    /// The protected screen that its owner agreed to use, by the number the helper gave it. 0 for none.
    pub agreed: u32,
    /// The display that it sees.
    pub display: String,
    pub input: Input,
}

/// Whether it goes through the helper. The rest does not need its rights, and it takes nothing else.
pub fn takes(input: &Input) -> bool {
    matches!(
        input,
        Input::Move { .. }
            | Input::MoveTo { .. }
            | Input::Button { .. }
            | Input::Scroll { .. }
            | Input::Key { .. }
            | Input::Text(_)
            | Input::ReleaseAll
    )
}

pub struct Offer {
    key: EphemeralPrivateKey,
    public: [u8; OFFER],
}

impl Offer {
    pub fn new() -> Result<Self> {
        let (key, public) = ephemeral()?;
        Ok(Self { key, public })
    }

    pub fn bytes(&self) -> [u8; OFFER] {
        self.public
    }

    /// `host` is the fingerprint of this computer, `allowed` knows those of the devices.
    pub fn accept(
        self,
        hello: &[u8],
        host: &str,
        allowed: impl Fn(&str) -> bool,
    ) -> Result<Opener> {
        let (key, rest) = hello.split_first_chunk::<OFFER>().context("no key")?;
        let (signed, cert) = rest.split_first_chunk::<SIGNATURE>().context("no name")?;
        // Nothing in the certificate counts before this: its fingerprint stands for all of it.
        let fingerprint = digest::digest(&digest::SHA256, cert);
        let fingerprint: String = fingerprint
            .as_ref()
            .iter()
            .map(|b| format!("{b:02x}"))
            .collect();
        ensure!(allowed(&fingerprint), "this device may not");
        let at = cert.windows(ED25519.len()).position(|w| w == ED25519);
        let public = at.and_then(|at| cert[at + ED25519.len()..].first_chunk::<32>());
        let public = public.context("no Ed25519 key")?;
        signature::UnparsedPublicKey::new(&signature::ED25519, public)
            .verify(&to_sign(host, &self.public, key), signed)
            .map_err(|_| anyhow!("wrong signature"))?;
        Ok(Opener(Cipher::new(self.key, key, &self.public, key)?))
    }
}

pub struct Opener(Cipher);

impl Opener {
    /// They have to come in the order they were sealed in, and none may be missing.
    pub fn open(&mut self, sealed: &[u8]) -> Result<Order> {
        let mut bytes = sealed.to_vec();
        let nonce = self.0.nonce();
        let open = self.0.key.open_in_place(nonce, Aad::empty(), &mut bytes);
        let bytes = open.map_err(|_| anyhow!("not from this device"))?;
        let (agreed, rest) = bytes.split_first_chunk::<4>().context("short")?;
        let (size, rest) = rest.split_first().context("short")?;
        let (display, input) = rest.split_at_checked(usize::from(*size)).context("short")?;
        let (input, used) = Input::decode(input)?.context("short")?;
        ensure!(used == rest.len() - display.len(), "too long");
        ensure!(takes(&input), "not for this");
        Ok(Order {
            agreed: u32::from_be_bytes(*agreed),
            display: String::from_utf8(display.into())?,
            input,
        })
    }
}

pub struct Sealer(Cipher);

impl Sealer {
    /// Also gives the answer to `offer`. `sign` signs with the key of the certificate that it returns too.
    pub fn answer(
        offer: &[u8; OFFER],
        host: &str,
        sign: impl FnOnce(&[u8]) -> Result<(Vec<u8>, Vec<u8>)>,
    ) -> Result<(Vec<u8>, Self)> {
        let (key, public) = ephemeral()?;
        let (cert, signed) = sign(&to_sign(host, offer, &public))?;
        let hello = [&public[..], &signed, &cert].concat();
        Ok((hello, Self(Cipher::new(key, offer, offer, &public)?)))
    }

    pub fn seal(&mut self, order: &Order) -> Result<Vec<u8>> {
        let mut bytes = order.agreed.to_be_bytes().to_vec();
        bytes.push(order.display.len().try_into()?);
        bytes.extend(order.display.as_bytes());
        bytes.extend(order.input.encode()?);
        let nonce = self.0.nonce();
        let done = self
            .0
            .key
            .seal_in_place_append_tag(nonce, Aad::empty(), &mut bytes);
        done.map_err(|_| anyhow!("cannot seal"))?;
        Ok(bytes)
    }
}

struct Cipher {
    key: LessSafeKey,
    used: u64,
}

impl Cipher {
    fn new(
        ours: EphemeralPrivateKey,
        theirs: &[u8; OFFER],
        offer: &[u8; OFFER],
        answer: &[u8; OFFER],
    ) -> Result<Self> {
        let salt = hkdf::Salt::new(hkdf::HKDF_SHA256, &[*offer, *answer].concat());
        let theirs = UnparsedPublicKey::new(&X25519, theirs);
        let key = agree_ephemeral(ours, &theirs, |shared| {
            let secret = salt.extract(shared);
            let key = secret.expand(&[b"zero-link guard input"], &CHACHA20_POLY1305)?;
            Ok::<_, ring::error::Unspecified>(LessSafeKey::new(UnboundKey::from(key)))
        });
        let key = key
            .and_then(|key| key)
            .map_err(|_| anyhow!("no common key"))?;
        Ok(Self { key, used: 0 })
    }

    /// Never the same twice for one key.
    fn nonce(&mut self) -> Nonce {
        let mut nonce = [0; NONCE_LEN];
        nonce[4..].copy_from_slice(&self.used.to_be_bytes());
        self.used += 1;
        Nonce::assume_unique_for_key(nonce)
    }
}

fn ephemeral() -> Result<(EphemeralPrivateKey, [u8; OFFER])> {
    let failed = |_| anyhow!("no random numbers");
    let key = EphemeralPrivateKey::generate(&X25519, &SystemRandom::new()).map_err(failed)?;
    let public = key.compute_public_key().map_err(failed)?;
    Ok((key, public.as_ref().try_into()?))
}

fn to_sign(host: &str, offer: &[u8], answer: &[u8]) -> Vec<u8> {
    [
        b"zero-link guard 1\0",
        host.as_bytes(),
        b"\0",
        offer,
        answer,
    ]
    .concat()
}

#[cfg(test)]
mod tests {
    use super::*;
    use ring::signature::Ed25519KeyPair;

    struct Device {
        cert: Vec<u8>,
        key: Ed25519KeyPair,
        fingerprint: String,
    }

    impl Device {
        fn new() -> Self {
            let key = rcgen::KeyPair::generate_for(&rcgen::PKCS_ED25519).unwrap();
            let cert = rcgen::CertificateParams::default()
                .self_signed(&key)
                .unwrap();
            let cert = cert.der().to_vec();
            let hash = digest::digest(&digest::SHA256, &cert);
            Self {
                fingerprint: hash.as_ref().iter().map(|b| format!("{b:02x}")).collect(),
                key: Ed25519KeyPair::from_pkcs8_maybe_unchecked(&key.serialize_der()).unwrap(),
                cert,
            }
        }

        fn answer(&self, offer: &[u8; OFFER], host: &str) -> (Vec<u8>, Sealer) {
            let sign = |m: &[u8]| Ok((self.cert.clone(), self.key.sign(m).as_ref().to_vec()));
            Sealer::answer(offer, host, sign).unwrap()
        }
    }

    fn order(usage: u16) -> Order {
        Order {
            agreed: 7,
            display: r"\\.\DISPLAY1".into(),
            input: Input::Key { usage, down: true },
        }
    }

    #[test]
    fn sealed_input_arrives_once_and_in_order() {
        let phone = Device::new();
        let offer = Offer::new().unwrap();
        let (hello, mut sealer) = phone.answer(&offer.bytes(), "pc");
        assert!(hello.len() < MAX);
        let mut opener = offer
            .accept(&hello, "pc", |by| by == phone.fingerprint)
            .unwrap();
        let sealed: Vec<_> = (0..4).map(|i| sealer.seal(&order(i)).unwrap()).collect();
        assert_eq!(opener.open(&sealed[0]).unwrap(), order(0));
        assert_eq!(opener.open(&sealed[1]).unwrap(), order(1));
        assert!(opener.open(&sealed[1]).is_err(), "again");

        let longest = Order {
            agreed: u32::MAX,
            display: "d".repeat(255),
            input: Input::Text("a".repeat(core_input::MAX_TEXT)),
        };
        assert!(sealer.seal(&longest).unwrap().len() < MAX);
    }

    #[test]
    fn a_missing_or_changed_one_ends_it() {
        let phone = Device::new();
        for change in [0, 1] {
            let offer = Offer::new().unwrap();
            let (hello, mut sealer) = phone.answer(&offer.bytes(), "pc");
            let mut opener = offer.accept(&hello, "pc", |_| true).unwrap();
            let mut sealed = sealer.seal(&order(1)).unwrap();
            if change == 0 {
                sealed = sealer.seal(&order(1)).unwrap();
            } else {
                sealed[3] ^= 1;
            }
            assert!(opener.open(&sealed).is_err());
        }
    }

    #[test]
    fn only_a_listed_device_gets_in() {
        let (phone, thief) = (Device::new(), Device::new());
        let accept = |hello: &[u8], offer: Offer| {
            let allowed = |by: &str| by == phone.fingerprint;
            offer.accept(hello, "pc", allowed).map(|_| ())
        };
        let offer = Offer::new().unwrap();
        let (hello, _) = phone.answer(&offer.bytes(), "pc");
        assert!(accept(&hello, offer).is_ok());
        assert!(accept(&hello, Offer::new().unwrap()).is_err(), "an old one");

        let offer = Offer::new().unwrap();
        let (hello, _) = thief.answer(&offer.bytes(), "pc");
        assert!(accept(&hello, offer).is_err(), "not on the list");

        // The certificate is no secret.
        let offer = Offer::new().unwrap();
        let (mut hello, _) = thief.answer(&offer.bytes(), "pc");
        hello.truncate(OFFER + SIGNATURE);
        hello.extend(&phone.cert);
        assert!(accept(&hello, offer).is_err(), "signed by another");

        let offer = Offer::new().unwrap();
        let (hello, _) = phone.answer(&offer.bytes(), "another pc");
        assert!(accept(&hello, offer).is_err(), "for another computer");

        // Whoever carries it puts a key of its own in.
        let offer = Offer::new().unwrap();
        let (mut hello, _) = phone.answer(&offer.bytes(), "pc");
        let (own, _) = thief.answer(&offer.bytes(), "pc");
        hello[..OFFER].copy_from_slice(&own[..OFFER]);
        assert!(accept(&hello, offer).is_err(), "another key");

        for cut in 0..hello.len() {
            assert!(accept(&hello[..cut], Offer::new().unwrap()).is_err());
        }
    }
}
