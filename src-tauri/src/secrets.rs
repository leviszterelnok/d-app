//! Helyi titoktár: a Google-fiók (refresh token + e-mail) AES-256-GCM-mel titkosítva.
//! A kulcs a főjelszóból származik (PBKDF2-HMAC-SHA256). A fájl a felhasználó config
//! mappájában van (Linux: ~/.config/d-app, Windows: %APPDATA%\d-app), a repón kívül.
//! A főjelszó nincs elmentve; a kulcs csak a futás idejére marad a memóriában.

use crate::state::err;
use aes_gcm::aead::{Aead, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::Sha256;
use std::path::{Path, PathBuf};

const ROUNDS: u32 = 310_000;
pub const MIN_MASTER_LEN: usize = 8;
const FILE_NAME: &str = "secrets.enc";

#[derive(Clone)]
pub struct Key {
    pub bytes: [u8; 32],
    pub salt: [u8; 16],
}

#[derive(Serialize, Deserialize)]
struct Envelope {
    v: u32,
    salt: String,
    nonce: String,
    data: String,
}

pub fn config_dir() -> PathBuf {
    let base = if cfg!(windows) {
        std::env::var_os("APPDATA").map(PathBuf::from)
    } else {
        std::env::var_os("XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
    };
    base.unwrap_or_else(|| PathBuf::from(".")).join("d-app")
}

fn store_path() -> PathBuf {
    config_dir().join(FILE_NAME)
}

pub fn exists() -> bool {
    store_path().is_file()
}

pub fn delete() {
    let _ = std::fs::remove_file(store_path());
}

pub fn derive(master: &str, salt: &[u8; 16]) -> [u8; 32] {
    pbkdf2::pbkdf2_hmac_array::<Sha256, 32>(master.as_bytes(), salt, ROUNDS)
}

/// Új kulcs új sóval (első indításkor, mentés előtt).
pub fn new_key(master: &str) -> Key {
    let mut salt = [0u8; 16];
    rand::thread_rng().fill_bytes(&mut salt);
    Key {
        bytes: derive(master, &salt),
        salt,
    }
}

pub fn save(key: &Key, plaintext: &[u8]) -> Result<(), String> {
    let cipher = Aes256Gcm::new_from_slice(&key.bytes).map_err(err)?;
    let mut nonce = [0u8; 12];
    rand::thread_rng().fill_bytes(&mut nonce);
    let data = cipher
        .encrypt(Nonce::from_slice(&nonce), plaintext)
        .map_err(|_| "a titkosítás nem sikerült".to_string())?;
    let envelope = Envelope {
        v: 1,
        salt: B64.encode(key.salt),
        nonce: B64.encode(nonce),
        data: B64.encode(data),
    };
    let dir = config_dir();
    std::fs::create_dir_all(&dir).map_err(err)?;
    let tmp = dir.join("secrets.tmp");
    std::fs::write(&tmp, serde_json::to_vec(&envelope).map_err(err)?).map_err(err)?;
    restrict(&tmp);
    std::fs::rename(&tmp, store_path()).map_err(err)
}

/// Főjelszóval feloldja a tárolót. Hibás jelszónál a GCM-hitelesítés bukik el.
pub fn load(master: &str) -> Result<(Key, Vec<u8>), String> {
    let raw = std::fs::read(store_path()).map_err(|_| "nincs mentett fiók".to_string())?;
    let envelope: Envelope = serde_json::from_slice(&raw).map_err(err)?;
    if envelope.v != 1 {
        return Err("ismeretlen tárolóformátum".to_string());
    }
    let salt: [u8; 16] = decode_exact(&envelope.salt)?;
    let nonce = B64.decode(&envelope.nonce).map_err(err)?;
    if nonce.len() != 12 {
        return Err("sérült tároló".to_string());
    }
    let data = B64.decode(&envelope.data).map_err(err)?;
    let key = Key {
        bytes: derive(master, &salt),
        salt,
    };
    let cipher = Aes256Gcm::new_from_slice(&key.bytes).map_err(err)?;
    let plain = cipher
        .decrypt(Nonce::from_slice(&nonce), data.as_slice())
        .map_err(|_| "hibás főjelszó".to_string())?;
    Ok((key, plain))
}

fn decode_exact<const N: usize>(text: &str) -> Result<[u8; N], String> {
    let bytes = B64.decode(text).map_err(err)?;
    bytes
        .try_into()
        .map_err(|_| "sérült tároló".to_string())
}

#[cfg(unix)]
fn restrict(path: &Path) {
    use std::os::unix::fs::PermissionsExt;
    let _ = std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o600));
}

#[cfg(not(unix))]
fn restrict(_path: &Path) {}
