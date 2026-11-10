import { api } from "../../core/api";
import { SessionMarker } from "../../core/sessions";

export const JOURNAL_PATH = "napló.md";
export const JOURNAL_SESSIONS_PATH = "napló-szessziók";

export interface JournalSession {
  path: string;
  startedAt: number;
  text: string;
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
  return sessions;
}

export function composeJournal(sessions: JournalSession[]): string {
  return sessions
    .map((session) => `<!--d-session:${encodeURIComponent(session.path)}:${session.startedAt}-->\n\n${session.text}`)
    .join("\n\n");
}

export function createSessionPath(startedAt: number): string {
  return `${JOURNAL_SESSIONS_PATH}/${sessionFileName(startedAt)}`;
}

export async function saveJournalSession(path: string, text: string): Promise<void> {
  await api.vaultWrite(path, text);
}

export async function persistJournal(text: string, markers: SessionMarker[]): Promise<void> {
  const lines = text.split("\n");
  const lineStarts: number[] = [];
  let offset = 0;
  for (const line of lines) {
    lineStarts.push(offset);
    offset += line.length + 1;
  }
  const ordered = markers
    .filter((marker): marker is SessionMarker & { path: string } => typeof marker.path === "string")
    .sort((a, b) => a.line - b.line);
  if (ordered.length === 0 || ordered.length !== markers.length) {
    throw new Error("A napló munkamenet-határai hiányoznak; a mentést nem lehet biztonságosan elvégezni.");
  }
  if (ordered.some((marker) => !marker.path.startsWith(`${JOURNAL_SESSIONS_PATH}/`) || !marker.path.endsWith(".md"))) {
    throw new Error("A napló munkamenet-hivatkozása érvénytelen; a mentés nem történt meg.");
  }
  const writes: Promise<void>[] = [];
  for (let index = 0; index < ordered.length; index++) {
    const marker = ordered[index];
    const line = Math.max(0, Math.min(marker.line, lines.length - 1));
    const start = lineStarts[line] + (lines[line] === "" ? 1 : 0);
    const next = ordered[index + 1];
    let end = next ? lineStarts[Math.max(0, Math.min(next.line, lines.length - 1))] : text.length;
    if (next && end > start && text[end - 1] === "\n") end--;
    const content = text.slice(Math.min(start, text.length), Math.max(Math.min(end, text.length), Math.min(start, text.length)));
    writes.push(api.vaultWrite(marker.path, content));
  }
  await Promise.all(writes);
}
