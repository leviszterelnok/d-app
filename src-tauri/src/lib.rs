mod api;
mod auth;
mod commands;
mod config;
mod drive;
mod pin;
mod profile;
mod secrets;
mod state;

/// Az app belépési pontja (desktop és Android közös).
#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .manage(state::AppState::new())
        .invoke_handler(tauri::generate_handler![
            commands::app_info,
            api::secrets_status,
            api::secrets_setup,
            api::secrets_unlock,
            api::auth_status,
            api::auth_login,
            api::auth_logout,
            api::pin_status,
            api::pin_set,
            api::pin_verify,
            api::avatar_get,
            api::avatar_set,
            api::config_read,
            api::config_write,
            api::vault_list,
            api::vault_read,
            api::vault_write,
            api::vault_mkdir,
            api::vault_delete,
        ])
        .run(tauri::generate_context!())
        .expect("a D indítása sikertelen");
}
