use serde::Serialize;

#[derive(Serialize)]
pub struct AppInfo {
    pub name: &'static str,
    pub version: &'static str,
    /// Igaz, ha a fordításkor megvannak a Google-kulcsok.
    pub google_configured: bool,
}

/// Alap információ a frontendnek. Később ide jönnek a Drive / auth / fájl parancsok.
#[tauri::command]
pub fn app_info() -> AppInfo {
    AppInfo {
        name: "D",
        version: env!("CARGO_PKG_VERSION"),
        google_configured: crate::config::is_google_configured(),
    }
}
