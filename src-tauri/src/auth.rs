//! Google bejelentkezés: installed-app flow, loopback-visszahívás és PKCE.
//! A fiók (refresh token + e-mail) az OS kulcstárában van, nem fájlban.

use crate::config;
use crate::state::err;
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine as _};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};

const KEYRING_SERVICE: &str = "hu.leviszterelnok.d";
const KEYRING_USER: &str = "account";
/// Csak a Drive-ban az app által létrehozott fájlokhoz fér hozzá.
const SCOPES: &str = "openid email profile https://www.googleapis.com/auth/drive.file";
const AUTH_URL: &str = "https://accounts.google.com/o/oauth2/v2/auth";
const TOKEN_URL: &str = "https://oauth2.googleapis.com/token";
const USERINFO_URL: &str = "https://openidconnect.googleapis.com/v1/userinfo";
const LOGIN_TIMEOUT: Duration = Duration::from_secs(300);

#[derive(Serialize, Deserialize, Clone)]
pub struct StoredAccount {
    pub refresh_token: String,
    pub email: Option<String>,
}

pub struct TokenSet {
    pub access_token: String,
    pub expires_in: u64,
    pub refresh_token: Option<String>,
}

#[derive(Deserialize)]
struct TokenResponse {
    access_token: String,
    expires_in: u64,
    refresh_token: Option<String>,
}

#[derive(Deserialize)]
struct UserInfo {
    email: Option<String>,
}

fn random_b64(bytes: usize) -> String {
    let mut buf = vec![0u8; bytes];
    rand::thread_rng().fill_bytes(&mut buf);
    URL_SAFE_NO_PAD.encode(buf)
}

fn client_id() -> Result<&'static str, String> {
    config::GOOGLE_CLIENT_ID
        .ok_or_else(|| "a fordítás nem tartalmaz Google kliens-azonosítót (-k)".to_string())
}

fn client_secret() -> Result<&'static str, String> {
    config::GOOGLE_CLIENT_SECRET
        .ok_or_else(|| "a fordítás nem tartalmaz kliens-titkot (-s)".to_string())
}

/// Teljes bejelentkezés: böngésző megnyitása, a visszahívás fogadása, kódcsere tokenre.
pub async fn login(http: &reqwest::Client) -> Result<TokenSet, String> {
    let listener = TcpListener::bind("127.0.0.1:0").await.map_err(err)?;
    let port = listener.local_addr().map_err(err)?.port();
    let redirect = format!("http://127.0.0.1:{port}");
    let verifier = random_b64(64);
    let challenge = URL_SAFE_NO_PAD.encode(Sha256::digest(verifier.as_bytes()));
    let state = random_b64(24);

    let mut url = url::Url::parse(AUTH_URL).map_err(err)?;
    url.query_pairs_mut()
        .append_pair("client_id", client_id()?)
        .append_pair("redirect_uri", &redirect)
        .append_pair("response_type", "code")
        .append_pair("scope", SCOPES)
        .append_pair("code_challenge", &challenge)
        .append_pair("code_challenge_method", "S256")
        .append_pair("access_type", "offline")
        .append_pair("prompt", "consent")
        .append_pair("state", &state);

    open::that(url.as_str()).map_err(|e| format!("nem nyitható meg a böngésző: {e}"))?;

    let code = tokio::time::timeout(LOGIN_TIMEOUT, accept_code(&listener, &state))
        .await
        .map_err(|_| "a bejelentkezés időtúllépés miatt megszakadt".to_string())??;

    exchange_code(http, &code, &verifier, &redirect).await
}

async fn accept_code(listener: &TcpListener, expected_state: &str) -> Result<String, String> {
    loop {
        let (mut stream, _) = listener.accept().await.map_err(err)?;
        let mut buf = vec![0u8; 8192];
        let n = stream.read(&mut buf).await.map_err(err)?;
        let request = String::from_utf8_lossy(&buf[..n]).into_owned();
        let target = request
            .lines()
            .next()
            .unwrap_or("")
            .split_whitespace()
            .nth(1)
            .unwrap_or("/")
            .to_owned();
        let parsed = url::Url::parse(&format!("http://127.0.0.1{target}")).map_err(err)?;

        let (mut code, mut state, mut error) = (None, None, None);
        for (key, value) in parsed.query_pairs() {
            match key.as_ref() {
                "code" => code = Some(value.into_owned()),
                "state" => state = Some(value.into_owned()),
                "error" => error = Some(value.into_owned()),
                _ => {}
            }
        }
        if code.is_none() && error.is_none() {
            // Nem a visszahívás (pl. böngésző-kérés): elutasítjuk, és várunk tovább.
            respond(&mut stream, "404 Not Found", "Nem található.").await;
            continue;
        }

        let outcome = match (error, state, code) {
            (Some(e), _, _) => Err(format!("a bejelentkezést megszakítottad: {e}")),
            (None, Some(s), Some(c)) if s == expected_state => Ok(c),
            _ => Err("érvénytelen válasz (állapot-ellenőrzés sikertelen)".to_string()),
        };
        let message = if outcome.is_ok() {
            "Kész. Zárd be ezt az ablakot, és térj vissza a D-be."
        } else {
            "A bejelentkezés sikertelen. Térj vissza a D-be."
        };
        respond(&mut stream, "200 OK", message).await;
        return outcome;
    }
}

async fn respond(stream: &mut TcpStream, status: &str, message: &str) {
    let html = format!(
        "<!doctype html><meta charset=utf-8><title>D</title>\
         <body style='font-family:sans-serif;background:#0d0d0d;color:#c8c8c2;padding:2rem'>\
         <p>{message}</p></body>"
    );
    let response = format!(
        "HTTP/1.1 {status}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{html}",
        html.len()
    );
    let _ = stream.write_all(response.as_bytes()).await;
    let _ = stream.shutdown().await;
}

async fn exchange_code(
    http: &reqwest::Client,
    code: &str,
    verifier: &str,
    redirect: &str,
) -> Result<TokenSet, String> {
    let response = http
        .post(TOKEN_URL)
        .form(&[
            ("code", code),
            ("client_id", client_id()?),
            ("client_secret", client_secret()?),
            ("redirect_uri", redirect),
            ("grant_type", "authorization_code"),
            ("code_verifier", verifier),
        ])
        .send()
        .await
        .map_err(err)?;
    parse_token(response).await
}

/// Access token frissítése a refresh tokenből.
pub async fn refresh(http: &reqwest::Client, refresh_token: &str) -> Result<TokenSet, String> {
    let response = http
        .post(TOKEN_URL)
        .form(&[
            ("client_id", client_id()?),
            ("client_secret", client_secret()?),
            ("refresh_token", refresh_token),
            ("grant_type", "refresh_token"),
        ])
        .send()
        .await
        .map_err(err)?;
    parse_token(response).await
}

async fn parse_token(response: reqwest::Response) -> Result<TokenSet, String> {
    let status = response.status();
    if !status.is_success() {
        let body = response.text().await.unwrap_or_default();
        return Err(format!("Google-hiba ({status}): {body}"));
    }
    let token: TokenResponse = response.json().await.map_err(err)?;
    Ok(TokenSet {
        access_token: token.access_token,
        expires_in: token.expires_in,
        refresh_token: token.refresh_token,
    })
}

/// A bejelentkezett fiók e-mail-címe (csak megjelenítésre).
pub async fn email_of(http: &reqwest::Client, access_token: &str) -> Result<Option<String>, String> {
    let response = http
        .get(USERINFO_URL)
        .bearer_auth(access_token)
        .send()
        .await
        .map_err(err)?;
    if !response.status().is_success() {
        return Err("nem sikerült lekérni a fiók adatait".to_string());
    }
    let info: UserInfo = response.json().await.map_err(err)?;
    Ok(info.email)
}

fn entry() -> Result<keyring::Entry, String> {
    keyring::Entry::new(KEYRING_SERVICE, KEYRING_USER).map_err(err)
}

pub fn load_account() -> Option<StoredAccount> {
    let raw = entry().ok()?.get_password().ok()?;
    serde_json::from_str(&raw).ok()
}

pub fn store_account(account: &StoredAccount) -> Result<(), String> {
    let raw = serde_json::to_string(account).map_err(err)?;
    entry()?.set_password(&raw).map_err(err)
}

pub fn clear_account() {
    if let Ok(e) = entry() {
        let _ = e.delete_credential();
    }
}
