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
    #[serde(default)]
    pin_length: Option<usize>,
    salt: String,
    hash: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PinStatus {
    pub exists: bool,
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

fn record_is_valid(raw: &str) -> bool {
    let Ok(record) = serde_json::from_str::<PinRecord>(raw) else {
        return false;
    };
    if record.v != 1 {
        return false;
    }
    matches!(record.pin_length, Some(4..=6))
        && matches!(B64.decode(record.salt), Ok(salt) if salt.len() == 16)
        && matches!(B64.decode(record.hash), Ok(hash) if hash.len() == 32)
}

pub async fn status(state: &AppState) -> Result<PinStatus, String> {
    let Some(raw) = drive::read(state, PROFILE, PIN_FILE).await? else {
        return Ok(PinStatus { exists: false });
    };
    if !record_is_valid(&raw) {
        drive::delete(state, PROFILE, PIN_FILE).await?;
        state.pin_guard.lock().map_err(err)?.reset();
        return Ok(PinStatus { exists: false });
    };
    Ok(PinStatus { exists: true })
}

/// Új PIN beállítása. Meglévő PIN felülírását nem engedi.
pub async fn set(state: &AppState, pin: &str) -> Result<(), String> {
    valid(pin)?;
    if status(state).await?.exists {
        return Err("a PIN már be van állítva".to_string());
    }
    let mut salt = [0u8; 16];
    rand::thread_rng().fill_bytes(&mut salt);
    let record = PinRecord {
        v: 1,
        pin_length: Some(pin.len()),
        salt: B64.encode(salt),
        hash: B64.encode(derive(pin, &salt)),
    };
    let raw = serde_json::to_string(&record).map_err(err)?;
    drive::write(state, PROFILE, PIN_FILE, &raw).await
}

pub async fn verify(state: &AppState, pin: &str) -> Result<bool, String> {
    valid(pin)?;
    state.pin_guard.lock().map_err(err)?.check()?;

    let raw = drive::read(state, PROFILE, PIN_FILE)
        .await?
        .ok_or("nincs PIN beállítva")?;
    if !record_is_valid(&raw) {
        return Err("a felhőben tárolt PIN formátuma hibás; helyreállítás szükséges".to_string());
    }
    let record: PinRecord = serde_json::from_str(&raw).map_err(err)?;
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

#[cfg(test)]
mod tests {
    use super::record_is_valid;
    use serde_json::json;

    fn record(pin_length: Option<usize>) -> String {
        let mut value = json!({
            "v": 1,
            "salt": "AAAAAAAAAAAAAAAAAAAAAA==",
            "hash": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
        });
        if let Some(length) = pin_length {
            value["pin_length"] = json!(length);
        }
        value.to_string()
    }

    #[test]
    fn accepts_only_records_with_a_supported_pin_length() {
        assert!(record_is_valid(&record(Some(4))));
        assert!(record_is_valid(&record(Some(6))));
        assert!(!record_is_valid(&record(Some(8))));
        assert!(!record_is_valid(&record(None)));
    }
}
