//! Tauri-parancsok a frontendnek: bejelentkezés, PIN, profilkép, konfig, D-mappás fájlelérés.

use crate::account_store;
use crate::auth::{self, StoredAccount};
use crate::drive::{self, Entry, VAULT};
use crate::pin;
use crate::profile;
use crate::state::{err, AppState};
use serde::Serialize;
use tauri::State;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct AuthStatus {
    pub signed_in: bool,
    pub email: Option<String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PinStatus {
    pub exists: bool,
}

#[tauri::command]
pub fn auth_status(state: State<'_, AppState>) -> Result<AuthStatus, String> {
    if state.account_snapshot().is_none() {
        if let Some(account) = account_store::load_account() {
            state.set_account(account)?;
        }
    }
    Ok(match state.account_snapshot() {
        Some(account) => AuthStatus {
            signed_in: true,
            email: account.email,
        },
        None => AuthStatus {
            signed_in: false,
            email: None,
        },
    })
}

#[tauri::command]
pub async fn auth_login(state: State<'_, AppState>) -> Result<AuthStatus, String> {
    let tokens = auth::login(&state.http).await?;
    let refresh_token = tokens
        .refresh_token
        .clone()
        .ok_or("a Google nem adott frissítő tokent, próbáld újra")?;
    let profile = auth::profile_of(&state.http, &tokens.access_token)
        .await
        .unwrap_or_default();
    // Nincs helyi mentés: a bejelentkezés az app megnyitásakor, a PIN a telefon zárolása.
    let account = StoredAccount {
        refresh_token,
        email: profile.email.clone(),
    };
    account_store::save_account(&account)?;
    state.set_account(account)?;
    state.set_session(&tokens.access_token, tokens.expires_in).await;
    Ok(AuthStatus {
        signed_in: true,
        email: profile.email,
    })
}

/// Kijelentkezés: a mentett fiók és a munkamenet törlődik.
#[tauri::command]
pub async fn auth_logout(state: State<'_, AppState>) -> Result<(), String> {
    account_store::delete_account();
    state.clear_account()?;
    state.clear_session().await;
    Ok(())
}

#[tauri::command]
pub async fn pin_status(state: State<'_, AppState>) -> Result<PinStatus, String> {
    Ok(PinStatus {
        exists: pin::status(&state).await?,
    })
}

#[tauri::command]
pub async fn pin_set(state: State<'_, AppState>, pin: String) -> Result<(), String> {
    pin::set(&state, &pin).await
}

/// PIN újraállítása: csak bejelentkezett fiókkal engedett.
#[tauri::command]
pub async fn pin_reset(state: State<'_, AppState>) -> Result<(), String> {
    if state.account_snapshot().is_none() {
        return Err("előbb jelentkezz be a Google-fiókoddal".to_string());
    }
    pin::reset(&state).await
}

#[tauri::command]
pub async fn pin_verify(state: State<'_, AppState>, pin: String) -> Result<bool, String> {
    pin::verify(&state, &pin).await
}

#[tauri::command]
pub async fn avatar_get(state: State<'_, AppState>) -> Result<Option<String>, String> {
    profile::get(&state).await
}

#[tauri::command]
pub async fn avatar_set(state: State<'_, AppState>, data_url: Option<String>) -> Result<(), String> {
    profile::set(&state, data_url).await
}

#[tauri::command]
pub async fn vault_list(state: State<'_, AppState>, path: String) -> Result<Vec<Entry>, String> {
    drive::list(&state, VAULT, &path).await
}

#[tauri::command]
pub async fn config_read(state: State<'_, AppState>) -> Result<Option<String>, String> {
    profile::config_read(&state).await
}

#[tauri::command]
pub async fn config_write(state: State<'_, AppState>, content: String) -> Result<(), String> {
    profile::config_write(&state, &content).await
}

#[tauri::command]
pub async fn vault_read(state: State<'_, AppState>, path: String) -> Result<Option<String>, String> {
    drive::read(&state, VAULT, &path).await
}

#[tauri::command]
pub async fn vault_write(
    state: State<'_, AppState>,
    path: String,
    content: String,
) -> Result<(), String> {
    drive::write(&state, VAULT, &path, &content).await
}

#[tauri::command]
pub async fn vault_mkdir(state: State<'_, AppState>, path: String) -> Result<(), String> {
    drive::mkdir(&state, VAULT, &path).await
}

#[tauri::command]
pub async fn vault_delete(state: State<'_, AppState>, path: String) -> Result<(), String> {
    drive::delete(&state, VAULT, &path).await
}
