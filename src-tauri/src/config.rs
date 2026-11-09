//! Fordításkor beégetett konfiguráció. A kulcsokat a build.sh adja át env-ben
//! (-k / -s kapcsolók). Soha ne kerüljenek a repóba.

/// OAuth kliens-azonosító (a `-k` kapcsoló).
pub const GOOGLE_CLIENT_ID: Option<&str> = option_env!("D_GOOGLE_CLIENT_ID");

/// OAuth kliens-titok (a `-s` kapcsoló). Csak Rust oldalon használjuk, a frontend nem látja.
pub const GOOGLE_CLIENT_SECRET: Option<&str> = option_env!("D_GOOGLE_CLIENT_SECRET");

pub fn is_google_configured() -> bool {
    GOOGLE_CLIENT_ID.is_some() && GOOGLE_CLIENT_SECRET.is_some()
}
