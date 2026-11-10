import { api } from "../../core/api";
import { SessionMarker } from "../../core/sessions";

export const JOURNAL_PATH = "napló.md";
export const JOURNAL_SESSIONS_PATH = "napló-szessziók";

export interface JournalSession {
  path: string;
  startedAt: number;
  text: string;
}

interface JournalCache {
  sessions: JournalSession[];
  synced: JournalSession[];
  revision: number;
  syncedRevision: number;
  savedAt: number;
}

const CACHE_DB = "d-app-local";
const CACHE_STORE = "snapshots";
const CACHE_KEY = "journal";
let database: Promise<IDBDatabase> | null = null;
let cacheUpdateQueue: Promise<void> = Promise.resolve();
let journalSync: Promise<void> | null = null;

function openCache(): Promise<IDBDatabase> {
  if (!database) database = new Promise((resolve, reject) => {
    const request = indexedDB.open(CACHE_DB, 1);
    request.onupgradeneeded = () => request.result.createObjectStore(CACHE_STORE);
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  return database;
}

async function readCache(): Promise<JournalCache | null> {
  try {
    const db = await openCache();
    return await new Promise((resolve, reject) => {
      const request = db.transaction(CACHE_STORE).objectStore(CACHE_STORE).get(CACHE_KEY);
      request.onsuccess = () => resolve((request.result as JournalCache | undefined) ?? null);
      request.onerror = () => reject(request.error);
    });
  } catch { return null; }
}

async function writeCache(cache: JournalCache): Promise<void> {
  const db = await openCache();
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(CACHE_STORE, "readwrite");
    tx.objectStore(CACHE_STORE).put(cache, CACHE_KEY);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
    tx.onabort = () => reject(tx.error);
  });
}

function sameSessions(a: JournalSession[], b: JournalSession[]): boolean {
  return a.length === b.length && a.every((session, index) =>
    session.path === b[index].path && session.text === b[index].text);
}

function splitComposedJournal(text: string, markers: SessionMarker[]): JournalSession[] {
  const lines = text.split("\n");
  const starts: number[] = [];
  let offset = 0;
  for (const line of lines) { starts.push(offset); offset += line.length + 1; }
  const ordered = markers.filter((marker): marker is SessionMarker & { path: string } => typeof marker.path === "string")
    .sort((a, b) => a.line - b.line);
  if (!ordered.length || ordered.length !== markers.length) throw new Error("A napló munkamenet-határai hiányoznak.");
  return ordered.map((marker, index) => {
    if (!marker.path.startsWith(`${JOURNAL_SESSIONS_PATH}/`) || !marker.path.endsWith(".md")) throw new Error("Érvénytelen napló-munkamenet útvonal.");
    const line = Math.max(0, Math.min(marker.line, lines.length - 1));
    const start = starts[line] + (lines[line] === "" ? 1 : 0);
    const next = ordered[index + 1];
    let end = next ? starts[Math.max(0, Math.min(next.line, lines.length - 1))] : text.length;
    if (next && end > start && text[end - 1] === "\n") end--;
    return { path: marker.path, startedAt: readStartedAt(marker.path.split("/").pop() ?? ""), text: text.slice(Math.min(start, text.length), Math.max(Math.min(end, text.length), Math.min(start, text.length))) };
  });
}

export async function cacheJournalSnapshot(text: string, markers: SessionMarker[]): Promise<void> {
  const sessions = splitComposedJournal(text, markers);
  const next = cacheUpdateQueue.then(async () => {
    const current = await readCache();
    const cache: JournalCache = {
      sessions,
      synced: current?.synced ?? [],
      revision: (current?.revision ?? 0) + 1,
      syncedRevision: current?.syncedRevision ?? 0,
      savedAt: Date.now(),
    };
    await writeCache(cache);
  });
  cacheUpdateQueue = next.catch(() => undefined);
  await next;
}

export function syncCachedJournal(): Promise<void> {
  if (journalSync) return journalSync;
  journalSync = syncCachedJournalOnce().finally(() => { journalSync = null; });
  return journalSync;
}

async function syncCachedJournalOnce(): Promise<void> {
  await cacheUpdateQueue;
  const cache = await readCache();
  if (!cache || cache.revision <= cache.syncedRevision) return;
  await api.vaultMkdir(JOURNAL_SESSIONS_PATH);
  const syncedByPath = new Map(cache.synced.map((session) => [session.path, session.text]));
  const changed = cache.sessions.filter((session) => syncedByPath.get(session.path) !== session.text);
  await Promise.all(changed
    .map((session) => api.vaultWrite(session.path, session.text)));
  const latest = await readCache();
  if (latest && latest.revision === cache.revision) {
    await writeCache({ ...latest, synced: cache.sessions, syncedRevision: cache.revision });
  }
}

let migrationPromise: Promise<void> | null = null;

function sessionFileName(startedAt: number): string {
  return `session-${startedAt}-${crypto.randomUUID()}.md`;
}

function readStartedAt(name: string): number {
  const match = /^session-(\d+)-/.exec(name);
  return match ? Number(match[1]) : 0;
}

function splitLegacy(content: string): Array<{ startedAt: number; text: string }> {
  const sections: Array<{ startedAt: number; lines: string[] }> = [];
  let current: { startedAt: number; lines: string[] } = { startedAt: Date.now(), lines: [] };
  const heading = /^## (\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$/;
  for (const line of content.split("\n")) {
    const match = heading.exec(line);
    if (!match) {
      current.lines.push(line);
      continue;
    }
    if (sections.length || current.lines.some((value) => value.length > 0)) sections.push(current);
    current = {
      startedAt: new Date(
        Number(match[1]),
        Number(match[2]) - 1,
        Number(match[3]),
        Number(match[4]),
        Number(match[5]),
      ).getTime(),
      lines: [],
    };
  }
  sections.push(current);
  return sections.map((section) => ({
    startedAt: section.startedAt,
    text: section.lines.join("\n").replace(/^\n+|\n+$/g, ""),
  }));
}

async function migrateLegacyJournalOnce(): Promise<void> {
  const legacyEntries = (await api.vaultList(""))
    .filter((entry) => !entry.folder
      && entry.name.endsWith(".md")
      && (entry.name === JOURNAL_PATH || /^napló-.+\.md$/u.test(entry.name)))
    .sort((a, b) => a.name.localeCompare(b.name));
  if (legacyEntries.length === 0) return;
  for (let sourceIndex = 0; sourceIndex < legacyEntries.length; sourceIndex++) {
    const sourcePath = legacyEntries[sourceIndex].name;
    const content = await api.vaultRead(sourcePath);
    if (content === null) throw new Error(`A napló nem tölthető be: ${sourcePath}`);
    const sections = splitLegacy(content);
    await Promise.all(sections.map((section, sectionIndex) => {
      const path = `${JOURNAL_SESSIONS_PATH}/session-${section.startedAt}-legacy-${sourceIndex}-${sectionIndex}.md`;
      return api.vaultWrite(path, section.text);
    }));
  }
  await Promise.all(legacyEntries.map((entry) => api.vaultDelete(entry.name)));
}

function migrateLegacyJournal(): Promise<void> {
  migrationPromise ??= migrateLegacyJournalOnce().catch((error) => {
    migrationPromise = null;
    throw error;
  });
  return migrationPromise;
}

export async function loadJournalSessions(): Promise<JournalSession[]> {
  const cached = await readCache();
  if (cached) {
    if (cached.revision > cached.syncedRevision) void syncCachedJournal().catch(() => undefined);
    return cached.sessions;
  }
  await api.vaultMkdir(JOURNAL_SESSIONS_PATH);
  await migrateLegacyJournal();
  const entries = (await api.vaultList(JOURNAL_SESSIONS_PATH))
    .filter((entry) => !entry.folder && entry.name.endsWith(".md"))
    .sort((a, b) => readStartedAt(a.name) - readStartedAt(b.name) || a.name.localeCompare(b.name));
  const sessions = await Promise.all(entries.map(async (entry) => {
    const path = `${JOURNAL_SESSIONS_PATH}/${entry.name}`;
    const text = await api.vaultRead(path);
    if (text === null) throw new Error(`A napló munkamenete eltűnt betöltés közben: ${entry.name}`);
    return { path, startedAt: readStartedAt(entry.name), text };
  }));
  await writeCache({ sessions, synced: sessions, revision: 1, syncedRevision: 1, savedAt: Date.now() }).catch(() => undefined);
  return sessions;
}

export function composeJournal(sessions: JournalSession[]): string {
  return sessions
    .map((session) => `<!--d-session:${encodeURIComponent(session.path)}:${session.startedAt}-->\n\n${session.text}`)
    .join("\n\n");
}

/** Napló tartalma a keresőhöz, az editorban látható sorszámokkal. */
export function composeJournalContent(sessions: JournalSession[]): string {
  return sessions.length ? `\n${sessions.map((session) => session.text).join("\n\n\n")}` : "";
}

export function createSessionPath(startedAt: number): string {
  return `${JOURNAL_SESSIONS_PATH}/${sessionFileName(startedAt)}`;
}

export async function saveJournalSession(path: string, text: string): Promise<void> {
  await api.vaultWrite(path, text);
}

export async function persistJournal(text: string, markers: SessionMarker[]): Promise<void> {
  const sessions = splitComposedJournal(text, markers);
  await cacheUpdateQueue;
  const current = await readCache();
  const syncedByPath = new Map((current?.synced ?? []).map((session) => [session.path, session.text]));
  await Promise.all(sessions.filter((session) => syncedByPath.get(session.path) !== session.text)
    .map((session) => api.vaultWrite(session.path, session.text)));
  const latest = await readCache();
  if (latest) await writeCache({
    ...latest,
    synced: sessions,
    syncedRevision: sameSessions(latest.sessions, sessions) ? latest.revision : latest.syncedRevision,
    savedAt: Date.now(),
  });
}
