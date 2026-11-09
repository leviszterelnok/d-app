//! Google Drive elérés, korlátozva a `D` mappára (a "vault").
//! A kívülről érkező útvonal csak szegmensekből állhat, `..` és rejtett nevek nélkül;
//! minden művelet a `D` mappa gyökeréből indul, így a mappán kívülre nincs út.

use crate::state::{err, AppState};
use serde::Deserialize;
use serde_json::json;

const API: &str = "https://www.googleapis.com/drive/v3";
const UPLOAD: &str = "https://www.googleapis.com/upload/drive/v3";
const FOLDER_MIME: &str = "application/vnd.google-apps.folder";
const TEXT_MIME: &str = "text/plain";
pub const ROOT_NAME: &str = "D";

#[derive(Deserialize)]
struct FileList {
    files: Vec<IdOnly>,
}

#[derive(Deserialize)]
struct IdOnly {
    id: String,
}

fn escape(s: &str) -> String {
    s.replace('\\', "\\\\").replace('\'', "\\'")
}

/// Egy útvonal-szegmens: nem üres, nem rejtett, nincs benne `/`, `..`, különleges karakter.
fn check_segment(segment: &str) -> Result<(), String> {
    let ok = !segment.is_empty()
        && segment.len() <= 200
        && !segment.starts_with('.')
        && segment
            .chars()
            .all(|c| c.is_alphanumeric() || matches!(c, '_' | '-' | '.' | ' '));
    if ok {
        Ok(())
    } else {
        Err(format!("érvénytelen név a D mappában: {segment}"))
    }
}

/// `dir/almappa/fájl.md` → (["dir", "almappa"], "fájl.md")
fn split_path(path: &str) -> Result<(Vec<&str>, &str), String> {
    let mut parts: Vec<&str> = path.split('/').collect();
    for part in &parts {
        check_segment(part)?;
    }
    let name = parts.pop().ok_or("üres útvonal")?;
    Ok((parts, name))
}

struct Drive<'a> {
    http: &'a reqwest::Client,
    token: String,
}

impl<'a> Drive<'a> {
    async fn new(state: &'a AppState) -> Result<Drive<'a>, String> {
        Ok(Drive {
            http: &state.http,
            token: state.access_token().await?,
        })
    }

    async fn find(&self, name: &str, parent: &str, folder: bool) -> Result<Option<String>, String> {
        let kind = if folder {
            format!("mimeType='{FOLDER_MIME}'")
        } else {
            format!("mimeType!='{FOLDER_MIME}'")
        };
        let query = format!(
            "name='{}' and '{}' in parents and trashed=false and {kind}",
            escape(name),
            escape(parent)
        );
        let list: FileList = self
            .http
            .get(format!("{API}/files"))
            .bearer_auth(&self.token)
            .query(&[("q", query.as_str()), ("fields", "files(id)"), ("pageSize", "1")])
            .send()
            .await
            .map_err(err)?
            .error_for_status()
            .map_err(err)?
            .json()
            .await
            .map_err(err)?;
        Ok(list.files.into_iter().next().map(|f| f.id))
    }

    async fn create(&self, name: &str, parent: &str, mime: &str) -> Result<String, String> {
        let created: IdOnly = self
            .http
            .post(format!("{API}/files"))
            .bearer_auth(&self.token)
            .query(&[("fields", "id")])
            .json(&json!({ "name": name, "mimeType": mime, "parents": [parent] }))
            .send()
            .await
            .map_err(err)?
            .error_for_status()
            .map_err(err)?
            .json()
            .await
            .map_err(err)?;
        Ok(created.id)
    }

    async fn ensure_folder(&self, name: &str, parent: &str) -> Result<String, String> {
        match self.find(name, parent, true).await? {
            Some(id) => Ok(id),
            None => self.create(name, parent, FOLDER_MIME).await,
        }
    }

    async fn upload(&self, id: &str, content: &str) -> Result<(), String> {
        self.http
            .patch(format!("{UPLOAD}/files/{id}?uploadType=media"))
            .bearer_auth(&self.token)
            .header("Content-Type", format!("{TEXT_MIME}; charset=utf-8"))
            .body(content.to_owned())
            .send()
            .await
            .map_err(err)?
            .error_for_status()
            .map_err(err)?;
        Ok(())
    }

    async fn download(&self, id: &str) -> Result<String, String> {
        self.http
            .get(format!("{API}/files/{id}"))
            .bearer_auth(&self.token)
            .query(&[("alt", "media")])
            .send()
            .await
            .map_err(err)?
            .error_for_status()
            .map_err(err)?
            .text()
            .await
            .map_err(err)
    }
}

/// Fájl olvasása a D mappán belül. `None`, ha nincs ilyen fájl.
pub async fn read(state: &AppState, path: &str) -> Result<Option<String>, String> {
    let (dirs, name) = split_path(path)?;
    let drive = Drive::new(state).await?;
    let mut parent = drive.ensure_folder(ROOT_NAME, "root").await?;
    for dir in dirs {
        match drive.find(dir, &parent, true).await? {
            Some(id) => parent = id,
            None => return Ok(None),
        }
    }
    match drive.find(name, &parent, false).await? {
        Some(id) => Ok(Some(drive.download(&id).await?)),
        None => Ok(None),
    }
}

/// Fájl írása a D mappán belül; a hiányzó mappákat létrehozza.
pub async fn write(state: &AppState, path: &str, content: &str) -> Result<(), String> {
    let (dirs, name) = split_path(path)?;
    let drive = Drive::new(state).await?;
    let mut parent = drive.ensure_folder(ROOT_NAME, "root").await?;
    for dir in dirs {
        parent = drive.ensure_folder(dir, &parent).await?;
    }
    let id = match drive.find(name, &parent, false).await? {
        Some(id) => id,
        None => drive.create(name, &parent, TEXT_MIME).await?,
    };
    drive.upload(&id, content).await
}
