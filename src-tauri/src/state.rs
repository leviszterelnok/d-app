//! Megosztott állapot: HTTP-kliens, munkamenet (access token), PIN-próbálkozás-zárolás.

use crate::auth;
use crate::pin::PinGuard;
use std::fmt::Display;
use std::sync::Mutex as StdMutex;
use std::time::{Duration, Instant};
use tokio::sync::Mutex;

/// Hibák egységes szöveggé alakítása (a frontend szövegként kapja).
pub fn err<E: Display>(e: E) -> String {
    e.to_string()
}

#[derive(Default)]
pub struct Session {
    pub access_token: Option<String>,
    pub expires_at: Option<Instant>,
}

pub struct AppState {
    pub http: reqwest::Client,
    pub session: Mutex<Session>,
    pub pin_guard: StdMutex<PinGuard>,
}

impl AppState {
    pub fn new() -> Self {
        let http = reqwest::Client::builder()
            .user_agent("D/0.1")
            .build()
            .expect("HTTP-kliens nem indítható");
        Self {
            http,
            session: Mutex::new(Session::default()),
            pin_guard: StdMutex::new(PinGuard::default()),
        }
    }

    /// Érvényes access token: a munkamenetből, vagy frissítéssel a kulcstárban lévő refresh tokenből.
    pub async fn access_token(&self) -> Result<String, String> {
        let mut session = self.session.lock().await;
        if let (Some(token), Some(expires)) = (&session.access_token, session.expires_at) {
            if Instant::now() < expires {
                return Ok(token.clone());
            }
        }
        let account = auth::load_account().ok_or_else(|| "nincs bejelentkezve".to_string())?;
        let tokens = auth::refresh(&self.http, &account.refresh_token).await?;
        session.access_token = Some(tokens.access_token.clone());
        session.expires_at =
            Some(Instant::now() + Duration::from_secs(tokens.expires_in.saturating_sub(60)));
        Ok(tokens.access_token)
    }

    pub async fn set_session(&self, access_token: &str, expires_in: u64) {
        let mut session = self.session.lock().await;
        session.access_token = Some(access_token.to_owned());
        session.expires_at = Some(Instant::now() + Duration::from_secs(expires_in.saturating_sub(60)));
    }

    pub async fn clear_session(&self) {
        *self.session.lock().await = Session::default();
    }
}
