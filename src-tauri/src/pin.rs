//! PIN-kód: PBKDF2-HMAC-SHA256 hash a `D_profile/pin.json` fájlban (Drive).
//! A hibás próbálkozások számlálója memóriában van (újraindítással nullázódik).

use crate::drive::{self, PROFILE};
use crate::state::{err, AppState};
use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::Sha256;
use subtle::ConstantTimeEq;

const PIN_FILE: &str = "pin.json";
const ROUNDS: u32 = 200_000;

#[derive(Serialize, Deserialize)]
struct PinRecord {
    v: u32,
    salt: String,
    hash: String,
}

fn valid(pin: &str) -> Result<(), String> {
    if (4..=6).contains(&pin.len()) && pin.bytes().all(|b| b.is_ascii_digit()) {
        Ok(())
    } else {
        Err("a PIN 4–6 számjegy legyen".to_string())
    }
}

fn derive(pin: &str, salt: &[u8]) -> [u8; 32] {
    pbkdf2::pbkdf2_hmac_array::<Sha256, 32>(pin.as_bytes(), salt, ROUNDS)
}

pub async fn status(state: &AppState) -> Result<bool, String> {
    Ok(drive::read(state, PROFILE, PIN_FILE).await?.is_some())
}

/// Új PIN beállítása. Meglévő PIN felülírását nem engedi.
pub async fn set(state: &AppState, pin: &str) -> Result<(), String> {
    valid(pin)?;
    if status(state).await? {
        return Err("a PIN már be van állítva".to_string());
    }
    let mut salt = [0u8; 16];
    rand::thread_rng().fill_bytes(&mut salt);
    let record = PinRecord {
        v: 1,
        salt: B64.encode(salt),
        hash: B64.encode(derive(pin, &salt)),
    };
    let raw = serde_json::to_string(&record).map_err(err)?;
    drive::write(state, PROFILE, PIN_FILE, &raw).await
}

/// PIN törlése (Google-bejelentkezés után), hogy új PIN álljon be. A bejelentkezés a feltétel.
pub async fn reset(state: &AppState) -> Result<(), String> {
    drive::delete(state, PROFILE, PIN_FILE).await?;
    state.pin_guard.lock().map_err(err)?.reset();
    Ok(())
}

pub async fn verify(state: &AppState, pin: &str) -> Result<bool, String> {
    state.pin_guard.lock().map_err(err)?.check()?;

    let raw = drive::read(state, PROFILE, PIN_FILE)
        .await?
        .ok_or("nincs PIN beállítva")?;
    let record: PinRecord = serde_json::from_str(&raw).map_err(err)?;
    if record.v != 1 {
        return Err("ismeretlen PIN-formátum".to_string());
    }
    let salt = B64.decode(&record.salt).map_err(err)?;
    let expected = B64.decode(&record.hash).map_err(err)?;
    let got = derive(pin, &salt);
    let matched: bool = got[..].ct_eq(&expected[..]).into();

    let mut guard = state.pin_guard.lock().map_err(err)?;
    if matched {
        guard.reset();
    } else {
        guard.failed();
    }
    Ok(matched)
}
