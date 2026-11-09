//! Megosztott állapot: HTTP-kliens, munkamenet, zárolás-számlálók, a feloldott kulcs és fiók.

use crate::auth::{self, StoredAccount};
use crate::secrets::Key;
use std::fmt::Display;
use std::sync::Mutex as StdMutex;
use std::time::{Duration, Instant};
use tokio::sync::Mutex;

pub fn err<E: Display>(e: E) -> String {
    e.to_string()
}

const FAILS_BEFORE_LOCK: u32 = 5;

/// Hibás próbálkozások számolása, rövid zárolással (memóriában).
#[derive(Default)]
pub struct AttemptGuard {
    fails: u32,
    locked_until: Option<Instant>,
}

impl AttemptGuard {
    pub fn check(&self) -> Result<(), String> {
        if let Some(until) = self.locked_until {
            let now = Instant::now();
            if now < until {
                let wait = (until - now).as_secs() + 1;
                return Err(format!("túl sok hibás próbálkozás, várj {wait} mp-et"));
            }
        }
        Ok(())
    }

    pub fn failed(&mut self) {
        self.fails += 1;
        if self.fails >= FAILS_BEFORE_LOCK {
            let secs = (30u64 << (self.fails - FAILS_BEFORE_LOCK).min(6)).min(3600);
            self.locked_until = Some(Instant::now() + Duration::from_secs(secs));
        }
    }

    pub fn reset(&mut self) {
        *self = Self::default();
    }
}

#[derive(Default)]
pub struct Session {
    pub access_token: Option<String>,
    pub expires_at: Option<Instant>,
}

pub struct AppState {
    pub http: reqwest::Client,
    pub session: Mutex<Session>,
    pub pin_guard: StdMutex<AttemptGuard>,
    pub master_guard: StdMutex<AttemptGuard>,
    pub key: StdMutex<Option<Key>>,
    pub account: StdMutex<Option<StoredAccount>>,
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
            pin_guard: StdMutex::new(AttemptGuard::default()),
            master_guard: StdMutex::new(AttemptGuard::default()),
            key: StdMutex::new(None),
            account: StdMutex::new(None),
        }
    }

    /// Érvényes access token: a munkamenetből, vagy frissítéssel a feloldott fiókból.
    pub async fn access_token(&self) -> Result<String, String> {
        {
            let session = self.session.lock().await;
            if let (Some(token), Some(expires)) = (&session.access_token, session.expires_at) {
                if Instant::now() < expires {
                    return Ok(token.clone());
                }
            }
        }
        let refresh_token = {
            let account = self.account.lock().map_err(err)?;
            let found = account.as_ref().map(|a| a.refresh_token.clone());
            found.ok_or_else(|| "nincs bejelentkezve".to_string())?
        };
        let tokens = auth::refresh(&self.http, &refresh_token).await?;
        let mut session = self.session.lock().await;
        session.access_token = Some(tokens.access_token.clone());
        session.expires_at =
            Some(Instant::now() + Duration::from_secs(tokens.expires_in.saturating_sub(60)));
        Ok(tokens.access_token)
    }

    pub async fn set_session(&self, access_token: &str, expires_in: u64) {
        let mut session = self.session.lock().await;
        session.access_token = Some(access_token.to_owned());
        session.expires_at =
            Some(Instant::now() + Duration::from_secs(expires_in.saturating_sub(60)));
    }

    pub async fn clear_session(&self) {
        *self.session.lock().await = Session::default();
    }

    pub fn set_account(&self, account: StoredAccount) -> Result<(), String> {
        *self.account.lock().map_err(err)? = Some(account);
        Ok(())
    }

    pub fn clear_account(&self) -> Result<(), String> {
        *self.account.lock().map_err(err)? = None;
        Ok(())
    }

    pub fn account_snapshot(&self) -> Option<StoredAccount> {
        self.account.lock().ok()?.clone()
    }

    pub fn set_key(&self, key: Option<Key>) -> Result<(), String> {
        *self.key.lock().map_err(err)? = key;
        Ok(())
    }

    pub fn current_key(&self) -> Result<Key, String> {
        self.key
            .lock()
            .map_err(err)?
            .clone()
            .ok_or_else(|| "előbb add meg a főjelszót".to_string())
    }
}
