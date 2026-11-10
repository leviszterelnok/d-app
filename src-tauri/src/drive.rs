//! Google Drive elérés. Két gyökér van a Drive-on, egymás mellett:
//! `D` (a napló és minden munkaterület-fájl) és `D_profile` (PIN, profilkép).
//! A kívülről érkező útvonal csak szegmensekből állhat: nincs `..`, nincs rejtett név.

use crate::state::{err, AppState};
use serde::{Deserialize, Serialize};
use serde_json::json;

const API: &str = "https://www.googleapis.com/drive/v3";
const UPLOAD: &str = "https://www.googleapis.com/upload/drive/v3";
const FOLDER_MIME: &str = "application/vnd.google-apps.folder";
const TEXT_MIME: &str = "text/plain";

pub const VAULT: &str = "D";
pub const PROFILE: &str = "D_profile";

#[derive(Serialize)]
pub struct Entry {
    pub name: String,
    pub folder: bool,
}

#[derive(Deserialize)]
struct FileList {
    #[serde(default)]
    files: Vec<FileItem>,
    #[serde(rename = "nextPageToken")]
    next_page: Option<String>,
}

#[derive(Deserialize)]
struct FileItem {
    id: String,
    name: String,
    #[serde(rename = "mimeType", default)]
    mime: String,
}

#[derive(Deserialize)]
struct IdOnly {
    id: String,
}

#[derive(Clone, Copy)]
enum Kind {
    File,
    Folder,
    Any,
}

impl Kind {
    fn clause(self) -> &'static str {
        match self {
            Kind::File => " and mimeType!='application/vnd.google-apps.folder'",
            Kind::Folder => " and mimeType='application/vnd.google-apps.folder'",
            Kind::Any => "",
        }
    }
}

fn escape(s: &str) -> String {
    s.replace('\\', "\\\\").replace('\'', "\\'")
}

fn url_with(base: &str, params: &[(&str, &str)]) -> Result<String, String> {
    let mut url = url::Url::parse(base).map_err(err)?;
    url.query_pairs_mut().extend_pairs(params.iter().copied());
    Ok(url.to_string())
}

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
        Err(format!("érvénytelen név: {segment}"))
    }
}

/// "a/b/c" → ["a", "b", "c"]; üres útvonal → [].
fn segments(path: &str) -> Result<Vec<&str>, String> {
    if path.is_empty() {
        return Ok(Vec::new());
    }
    let parts: Vec<&str> = path.split('/').collect();
    for part in &parts {
        check_segment(part)?;
    }
    Ok(parts)
}

/// "a/b/c" → (["a", "b"], "c").
fn split_file(path: &str) -> Result<(Vec<&str>, &str), String> {
    let mut parts = segments(path)?;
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

    async fn query(
        &self,
        q: &str,
        fields: &str,
        page_size: &str,
        page_token: Option<&str>,
    ) -> Result<FileList, String> {
        let mut params = vec![("q", q), ("fields", fields), ("pageSize", page_size)];
        if let Some(token) = page_token {
            params.push(("pageToken", token));
        }
        let url = url_with(&format!("{API}/files"), &params)?;
        self.http
            .get(url)
            .bearer_auth(&self.token)
            .send()
            .await
            .map_err(err)?
            .error_for_status()
            .map_err(err)?
            .json()
            .await
            .map_err(err)
    }

    async fn find(&self, name: &str, parent: &str, kind: Kind) -> Result<Option<String>, String> {
        let q = format!(
            "name='{}' and '{}' in parents and trashed=false{}",
            escape(name),
            escape(parent),
            kind.clause()
        );
        let list = self.query(&q, "files(id,name,mimeType)", "1", None).await?;
        Ok(list.files.into_iter().next().map(|f| f.id))
    }

    async fn children(&self, parent: &str) -> Result<Vec<FileItem>, String> {
        let q = format!("'{}' in parents and trashed=false", escape(parent));
        let mut out = Vec::new();
        let mut token: Option<String> = None;
        loop {
            let list = self
                .query(
                    &q,
                    "nextPageToken,files(id,name,mimeType)",
                    "200",
                    token.as_deref(),
                )
                .await?;
            out.extend(list.files);
            match list.next_page {
                Some(next) => token = Some(next),
                None => break,
            }
        }
        out.sort_by_key(|f| (f.mime != FOLDER_MIME, f.name.to_lowercase()));
        Ok(out)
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
        match self.find(name, parent, Kind::Folder).await? {
            Some(id) => Ok(id),
            None => self.create(name, parent, FOLDER_MIME).await,
        }
    }

    /// A gyökértől lefelé végigmegy az `dirs` mappákon; `create` esetén létrehozza őket.
    async fn walk(&self, top: &str, dirs: &[&str], create: bool) -> Result<Option<String>, String> {
        let root = if create {
            Some(self.ensure_folder(top, "root").await?)
        } else {
            self.find(top, "root", Kind::Folder).await?
        };
        let Some(mut parent) = root else {
            return Ok(None);
        };
        for dir in dirs {
            parent = if create {
                self.ensure_folder(dir, &parent).await?
            } else {
                match self.find(dir, &parent, Kind::Folder).await? {
                    Some(id) => id,
                    None => return Ok(None),
                }
            };
        }
        Ok(Some(parent))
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

    async fn remove(&self, id: &str) -> Result<(), String> {
        self.http
            .delete(format!("{API}/files/{id}"))
            .bearer_auth(&self.token)
            .send()
            .await
            .map_err(err)?
            .error_for_status()
            .map_err(err)?;
        Ok(())
    }

    async fn rename(&self, id: &str, name: &str) -> Result<(), String> {
        self.http
            .patch(format!("{API}/files/{id}"))
            .bearer_auth(&self.token)
            .json(&json!({ "name": name }))
            .send()
            .await
            .map_err(err)?
            .error_for_status()
            .map_err(err)?;
        Ok(())
    }
}

/// Fájl olvasása a `top` gyökéren belül. `None`, ha nincs ilyen fájl.
pub async fn read(state: &AppState, top: &str, path: &str) -> Result<Option<String>, String> {
    let (dirs, name) = split_file(path)?;
    let drive = Drive::new(state).await?;
    let Some(parent) = drive.walk(top, &dirs, false).await? else {
        return Ok(None);
    };
    match drive.find(name, &parent, Kind::File).await? {
        Some(id) => Ok(Some(drive.download(&id).await?)),
        None => Ok(None),
    }
}

/// Fájl írása a `top` gyökéren belül; a hiányzó mappákat létrehozza.
pub async fn write(state: &AppState, top: &str, path: &str, content: &str) -> Result<(), String> {
    let (dirs, name) = split_file(path)?;
    let drive = Drive::new(state).await?;
    let Some(parent) = drive.walk(top, &dirs, true).await? else {
        return Err("a mappa nem hozható létre".to_string());
    };
    let id = match drive.find(name, &parent, Kind::File).await? {
        Some(id) => id,
        None => drive.create(name, &parent, TEXT_MIME).await?,
    };
    drive.upload(&id, content).await
}

/// Egy mappa tartalma: mappák előre, név szerint rendezve.
pub async fn list(state: &AppState, top: &str, dir: &str) -> Result<Vec<Entry>, String> {
    let dirs = segments(dir)?;
    let drive = Drive::new(state).await?;
    let Some(parent) = drive.walk(top, &dirs, false).await? else {
        return Ok(Vec::new());
    };
    Ok(drive
        .children(&parent)
        .await?
        .into_iter()
        .map(|f| Entry {
            folder: f.mime == FOLDER_MIME,
            name: f.name,
        })
        .collect())
}

pub async fn mkdir(state: &AppState, top: &str, path: &str) -> Result<(), String> {
    let dirs = segments(path)?;
    if dirs.is_empty() {
        return Err("üres mappanév".to_string());
    }
    let drive = Drive::new(state).await?;
    drive.walk(top, &dirs, true).await?;
    Ok(())
}

pub async fn delete(state: &AppState, top: &str, path: &str) -> Result<(), String> {
    let (dirs, name) = split_file(path)?;
    let drive = Drive::new(state).await?;
    let Some(parent) = drive.walk(top, &dirs, false).await? else {
        return Ok(());
    };
    if let Some(id) = drive.find(name, &parent, Kind::Any).await? {
        drive.remove(&id).await?;
    }
    Ok(())
}

pub async fn rename(state: &AppState, top: &str, path: &str, new_name: &str) -> Result<(), String> {
    check_segment(new_name)?;
    let (dirs, name) = split_file(path)?;
    let drive = Drive::new(state).await?;
    let Some(parent) = drive.walk(top, &dirs, false).await? else {
        return Err("a fájl vagy mappa nem található".to_string());
    };
    let id = drive
        .find(name, &parent, Kind::Folder)
        .await?
        .ok_or_else(|| "a fájl vagy mappa nem található".to_string())?;
    drive.rename(&id, new_name).await
}
