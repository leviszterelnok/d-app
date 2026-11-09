//! Tauri-parancsok a frontendnek: főjelszó, bejelentkezés, PIN, profilkép, D-mappás fájlelérés.

use crate::auth::{self, StoredAccount};
use crate::drive::{self, Entry, VAULT};
use crate::pin;
use crate::profile;
use crate::secrets::{self, MIN_MASTER_LEN};
use crate::state::{err, AppState};
use serde::Serialize;
use tauri::State;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SecretsStatus {
    pub has_store: bool,
}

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
pub fn secrets_status() -> SecretsStatus {
    SecretsStatus {
        has_store: secrets::exists(),
    }
}

/// Első indítás: főjelszó beállítása (még nincs mentés, a bejelentkezés írja).
#[tauri::command]
pub async fn secrets_setup(state: State<'_, AppState>, master: String) -> Result<(), String> {
    if secrets::exists() {
        return Err("már van mentett fiók".to_string());
    }
    if master.chars().count() < MIN_MASTER_LEN {
        return Err(format!("a főjelszó legalább {MIN_MASTER_LEN} karakter legyen"));
    }
    state.set_key(Some(secrets::new_key(&master)))?;
    Ok(())
}

/// Főjelszóval feloldja a titkosított fiókot.
#[tauri::command]
pub async fn secrets_unlock(state: State<'_, AppState>, master: String) -> Result<(), String> {
    state.master_guard.lock().map_err(err)?.check()?;
    if !secrets::exists() {
        return Err("nincs mentett fiók".to_string());
    }
    match secrets::load(&master) {
        Ok((key, plain)) => {
            state.master_guard.lock().map_err(err)?.reset();
            let account: StoredAccount = serde_json::from_slice(&plain).map_err(err)?;
            state.set_key(Some(key))?;
            state.set_account(account)?;
            Ok(())
        }
        Err(message) => {
            state.master_guard.lock().map_err(err)?.failed();
            Err(message)
        }
    }
}

#[tauri::command]
pub fn auth_status(state: State<'_, AppState>) -> AuthStatus {
    match state.account_snapshot() {
        Some(account) => AuthStatus {
            signed_in: true,
            email: account.email,
        },
        None => AuthStatus {
            signed_in: false,
            email: None,
        },
    }
}

#[tauri::command]
pub async fn auth_login(state: State<'_, AppState>) -> Result<AuthStatus, String> {
    let key = state.current_key()?;
    let tokens = auth::login(&state.http).await?;
    let refresh_token = tokens
        .refresh_token
        .clone()
        .ok_or("a Google nem adott frissítő tokent, próbáld újra")?;
    let profile = auth::profile_of(&state.http, &tokens.access_token)
        .await
        .unwrap_or_default();
    let account = StoredAccount {
        refresh_token,
        email: profile.email.clone(),
    };
    let plain = serde_json::to_vec(&account).map_err(err)?;
    secrets::save(&key, &plain)?;
    state.set_account(account)?;
    state.set_session(&tokens.access_token, tokens.expires_in).await;
    Ok(AuthStatus {
        signed_in: true,
        email: profile.email,
    })
}

/// Kijelentkezés: a titkosított fiók törlődik, a következő indításkor újra be kell állítani.
#[tauri::command]
pub async fn auth_logout(state: State<'_, AppState>) -> Result<(), String> {
    secrets::delete();
    state.clear_account()?;
    state.set_key(None)?;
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
