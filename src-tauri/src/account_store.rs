//! Helyi fiók-tároló: a Google-fiók (refresh token + e-mail) AES-256-GCM-mel titkosítva a
//! config mappában. A kulcs egy véletlen eszközkulcs (`device.key`, 600-as jogok) ugyanott.
//! Így a bejelentkezés újraindítás után is megmarad; a PIN a képernyő-zárolás marad.

use crate::auth::StoredAccount;
use crate::state::err;
use aes_gcm::aead::{Aead, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

const ACCOUNT_FILE: &str = "account.enc";
const KEY_FILE: &str = "device.key";

#[derive(Serialize, Deserialize)]
struct Envelope {
    v: u32,
    nonce: String,
    data: String,
}

fn config_dir() -> PathBuf {
    let base = if cfg!(windows) {
        std::env::var_os("APPDATA").map(PathBuf::from)
    } else {
        std::env::var_os("XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
    };
    base.unwrap_or_else(|| PathBuf::from(".")).join("d-app")
}

/// Az eszközkulcs: első híváskor létrejön, utána ugyanaz marad.
fn device_key() -> Result<[u8; 32], String> {
    let path = config_dir().join(KEY_FILE);
    if path.is_file() {
        let raw = std::fs::read(&path).map_err(err)?;
        return raw
            .try_into()
            .map_err(|_| "sérült eszközkulcs".to_string());
    }
    let mut key = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut key);
    write_private(&path, &key)?;
    Ok(key)
}

pub fn save_account(account: &StoredAccount) -> Result<(), String> {
    let key = device_key()?;
    let cipher = Aes256Gcm::new_from_slice(&key[..]).map_err(err)?;
    let mut nonce = [0u8; 12];
    rand::thread_rng().fill_bytes(&mut nonce);
    let plain = serde_json::to_vec(account).map_err(err)?;
    let data = cipher
        .encrypt(Nonce::from_slice(&nonce), plain.as_slice())
        .map_err(|_| "a titkosítás nem sikerült".to_string())?;
    let envelope = Envelope {
        v: 1,
        nonce: B64.encode(nonce),
        data: B64.encode(data),
    };
    let raw = serde_json::to_vec(&envelope).map_err(err)?;
    write_private(&config_dir().join(ACCOUNT_FILE), &raw)
}

/// A mentett fiók, ha van és olvasható. Hibás vagy hiányzó fájlnál `None`.
pub fn load_account() -> Option<StoredAccount> {
    let raw = std::fs::read(config_dir().join(ACCOUNT_FILE)).ok()?;
    let envelope: Envelope = serde_json::from_slice(&raw).ok()?;
    if envelope.v != 1 {
        return None;
    }
    let nonce = B64.decode(envelope.nonce).ok()?;
    if nonce.len() != 12 {
        return None;
    }
    let data = B64.decode(envelope.data).ok()?;
    let key = device_key().ok()?;
    let cipher = Aes256Gcm::new_from_slice(&key[..]).ok()?;
    let plain = cipher
        .decrypt(Nonce::from_slice(&nonce), data.as_slice())
        .ok()?;
    serde_json::from_slice(&plain).ok()
}

pub fn delete_account() {
    let _ = std::fs::remove_file(config_dir().join(ACCOUNT_FILE));
}

fn write_private(path: &Path, bytes: &[u8]) -> Result<(), String> {
    if let Some(dir) = path.parent() {
        std::fs::create_dir_all(dir).map_err(err)?;
    }
    let tmp = path.with_extension("tmp");
    std::fs::write(&tmp, bytes).map_err(err)?;
    restrict(&tmp);
    std::fs::rename(&tmp, path).map_err(err)
}

#[cfg(unix)]
fn restrict(path: &Path) {
    use std::os::unix::fs::PermissionsExt;
    let _ = std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o600));
}

#[cfg(not(unix))]
fn restrict(_path: &Path) {}
