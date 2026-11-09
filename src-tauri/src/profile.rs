//! Profilkép: alapból a Google-fiók képe, cserélhető. A választott kép a `D_profile/avatar.json`-ban van.

use crate::auth;
use crate::drive::{self, PROFILE};
use crate::state::{err, AppState};
use base64::{engine::general_purpose::STANDARD as B64, Engine as _};
use serde::{Deserialize, Serialize};

const AVATAR_FILE: &str = "avatar.json";
const MAX_DATA_URL: usize = 400_000;
const MAX_GOOGLE_BYTES: usize = 300_000;

#[derive(Serialize, Deserialize)]
struct AvatarRecord {
    #[serde(rename = "dataUrl")]
    data_url: Option<String>,
}

/// A megjelenítendő profilkép: saját, ha van; különben a Google-fiók képe.
pub async fn get(state: &AppState) -> Result<Option<String>, String> {
    if let Some(raw) = drive::read(state, PROFILE, AVATAR_FILE).await? {
        let record: AvatarRecord = serde_json::from_str(&raw).map_err(err)?;
        if let Some(url) = record.data_url {
            return Ok(Some(url));
        }
    }
    google_picture(state).await
}

/// Saját profilkép beállítása (`None` = vissza a Google-képre).
pub async fn set(state: &AppState, data_url: Option<String>) -> Result<(), String> {
    if let Some(url) = &data_url {
        if !url.starts_with("data:image/") || url.len() > MAX_DATA_URL {
            return Err("érvénytelen vagy túl nagy kép".to_string());
        }
    }
    let raw = serde_json::to_string(&AvatarRecord { data_url }).map_err(err)?;
    drive::write(state, PROFILE, AVATAR_FILE, &raw).await
}

async fn google_picture(state: &AppState) -> Result<Option<String>, String> {
    let token = state.access_token().await?;
    let profile = auth::profile_of(&state.http, &token).await?;
    let Some(url) = profile.picture else {
        return Ok(None);
    };
    let response = state.http.get(&url).send().await.map_err(err)?;
    if !response.status().is_success() {
        return Ok(None);
    }
    let mime = response
        .headers()
        .get("content-type")
        .and_then(|v| v.to_str().ok())
        .unwrap_or("image/jpeg")
        .to_string();
    if !mime.starts_with("image/") {
        return Ok(None);
    }
    let bytes = response.bytes().await.map_err(err)?;
    if bytes.len() > MAX_GOOGLE_BYTES {
        return Ok(None);
    }
    Ok(Some(format!("data:{mime};base64,{}", B64.encode(bytes))))
}

const CONFIG_FILE: &str = "config.json";
const MAX_CONFIG_BYTES: usize = 200_000;

/// A felhasználói konfig (billentyűparancsok, beállítások) nyers JSON-ja a `D_profile/config.json`-ból.
pub async fn config_read(state: &AppState) -> Result<Option<String>, String> {
    drive::read(state, PROFILE, CONFIG_FILE).await
}

/// Konfig mentése. A tartalmat a frontend állítja össze; a backend csak méretet ellenőriz.
pub async fn config_write(state: &AppState, content: &str) -> Result<(), String> {
    if content.len() > MAX_CONFIG_BYTES {
        return Err("a konfig túl nagy".to_string());
    }
    drive::write(state, PROFILE, CONFIG_FILE, content).await
}
