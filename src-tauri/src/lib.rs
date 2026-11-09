mod commands;
mod config;

/// Az app belépési pontja (desktop és Android közös).
#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![commands::app_info])
        .run(tauri::generate_context!())
        .expect("a D indítása sikertelen");
}
