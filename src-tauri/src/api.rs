//! Tauri-parancsok a frontendnek: bejelentkezés, PIN, D-mappás fájlelérés.

use crate::auth::{self, StoredAccount};
use crate::drive;
use crate::pin;
use crate::state::AppState;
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
pub fn auth_status() -> AuthStatus {
    match auth::load_account() {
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
    let tokens = auth::login(&state.http).await?;
    let refresh_token = tokens
        .refresh_token
        .clone()
        .ok_or("a Google nem adott frissítő tokent, próbáld újra")?;
    let email = auth::email_of(&state.http, &tokens.access_token)
        .await
        .unwrap_or(None);
    auth::store_account(&StoredAccount {
        refresh_token,
        email: email.clone(),
    })?;
    state.set_session(&tokens.access_token, tokens.expires_in).await;
    Ok(AuthStatus {
        signed_in: true,
        email,
    })
}

#[tauri::command]
pub async fn auth_logout(state: State<'_, AppState>) -> Result<(), String> {
    auth::clear_account();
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

/// Fájl olvasása a D mappából (`None`, ha nincs). Az útvonalat a backend validálja.
#[tauri::command]
pub async fn vault_read(state: State<'_, AppState>, path: String) -> Result<Option<String>, String> {
    drive::read(&state, &path).await
}

/// Fájl írása a D mappába; a hiányzó mappákat létrehozza.
#[tauri::command]
pub async fn vault_write(
    state: State<'_, AppState>,
    path: String,
    content: String,
) -> Result<(), String> {
    drive::write(&state, &path, &content).await
}
