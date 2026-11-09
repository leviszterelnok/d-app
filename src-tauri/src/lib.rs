mod api;
mod auth;
mod commands;
mod config;
mod drive;
mod pin;
mod state;

/// Az app belépési pontja (desktop és Android közös).
#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .manage(state::AppState::new())
        .invoke_handler(tauri::generate_handler![
            commands::app_info,
            api::auth_status,
            api::auth_login,
            api::auth_logout,
            api::pin_status,
            api::pin_set,
            api::pin_verify,
            api::vault_read,
            api::vault_write,
        ])
        .run(tauri::generate_context!())
        .expect("a D indítása sikertelen");
}
