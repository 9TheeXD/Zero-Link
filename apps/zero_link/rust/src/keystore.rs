//! The key of the SSH vault, in the place where the system keeps secrets. It is made on first use.
//! Without such a place there is no vault: a key in a plain file would protect nothing.
use anyhow::Result;
use core_ssh::messages::detailed;
use std::fmt::Display;

pub const NO_KEYSTORE: &str = "This device has no place to keep secrets";

#[cfg(any(windows, target_vendor = "apple"))]
const SERVICE: &str = "Zero Link";
#[cfg(not(target_os = "android"))]
const LABEL: &str = "Zero Link SSH";

fn none(error: impl Display) -> anyhow::Error {
    detailed(NO_KEYSTORE, error)
}

#[cfg(not(target_os = "android"))]
fn new() -> Result<Vec<u8>> {
    use ring::rand::{SecureRandom, SystemRandom};
    let mut key = vec![0; 32];
    let random = SystemRandom::new();
    random
        .fill(&mut key)
        .map_err(|_| anyhow::anyhow!("no random numbers"))?;
    Ok(key)
}

/// Any service that speaks the Secret Service protocol, such as GNOME Keyring or KWallet.
#[cfg(target_os = "linux")]
pub async fn key() -> Result<Vec<u8>> {
    use secret_service::{EncryptionType, SecretService};
    let attributes = std::collections::HashMap::from([("application", "zero-link-ssh")]);
    let find = async {
        let service = SecretService::connect(EncryptionType::Dh).await?;
        let store = match service.get_default_collection().await {
            // Never used before: the system asks the user for a password.
            Err(secret_service::Error::NoResult) => {
                service.create_collection("Default", "default").await?
            }
            found => found?,
        };
        store.unlock().await?; // the system may ask the user
        if let Some(item) = store.search_items(attributes.clone()).await?.first() {
            return item.get_secret().await.map(Ok);
        }
        let key = new();
        if let Ok(key) = &key {
            let kind = "application/octet-stream";
            store
                .create_item(LABEL, attributes, key, false, kind)
                .await?;
        }
        Ok(key)
    };
    find.await.map_err(|e: secret_service::Error| none(e))?
}

#[cfg(windows)]
pub async fn key() -> Result<Vec<u8>> {
    use windows::core::{HSTRING, PWSTR};
    use windows::Win32::Foundation::ERROR_NOT_FOUND;
    use windows::Win32::Security::Credentials::*;
    let target = HSTRING::from(format!("{SERVICE}/{LABEL}"));
    let mut found = std::ptr::null_mut();
    // SAFETY: on success `found` is ours until `CredFree`, and its blob has the size it says.
    unsafe {
        match CredReadW(&target, CRED_TYPE_GENERIC, None, &mut found) {
            Ok(()) => {
                let size = (*found).CredentialBlobSize as usize;
                let key = std::slice::from_raw_parts((*found).CredentialBlob, size).to_vec();
                CredFree(found.cast());
                return Ok(key);
            }
            Err(e) if e.code() == ERROR_NOT_FOUND.to_hresult() => {}
            Err(e) => return Err(none(e)),
        }
    }
    let mut key = new()?;
    let credential = CREDENTIALW {
        Type: CRED_TYPE_GENERIC,
        TargetName: PWSTR(target.as_ptr().cast_mut()),
        CredentialBlobSize: key.len() as u32,
        CredentialBlob: key.as_mut_ptr(),
        Persist: CRED_PERSIST_LOCAL_MACHINE,
        ..Default::default()
    };
    // SAFETY: everything it points to lives until the call returns.
    unsafe { CredWriteW(&credential, 0) }.map_err(none)?;
    Ok(key)
}

#[cfg(target_vendor = "apple")]
pub async fn key() -> Result<Vec<u8>> {
    use security_framework::passwords::{get_generic_password, set_generic_password};
    const NOT_FOUND: i32 = -25300;
    match get_generic_password(SERVICE, LABEL) {
        Err(e) if e.code() == NOT_FOUND => {
            let key = new()?;
            set_generic_password(SERVICE, LABEL, &key).map_err(none)?;
            Ok(key)
        }
        found => found.map_err(none),
    }
}

/// Java has to bring it, see `VaultKey.kt`.
#[cfg(target_os = "android")]
pub async fn key() -> Result<Vec<u8>> {
    Err(none("no key came from the Android Keystore"))
}
