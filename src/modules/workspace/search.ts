import { api } from "../../core/api";
import { JOURNAL_PATH, JOURNAL_SESSIONS_PATH, loadJournalSessions } from "./journal";

/**
 * Keresés az összes jegyzetben (a D mappa .md fájljaiban, almappákkal együtt).
 * Kis-nagybetű független, sorokra bontva; találatra a fájl megnyílik.
 */

const MAX_HITS = 200;
const DEBOUNCE_MS = 250;

interface Hit {
  path: string;
  line: number;
  text: string;
}

async function collectMarkdown(dir: string, out: string[]): Promise<void> {
  for (const entry of await api.vaultList(dir)) {
    const path = dir ? `${dir}/${entry.name}` : entry.name;
    if (path === JOURNAL_SESSIONS_PATH || path.startsWith(`${JOURNAL_SESSIONS_PATH}/`)) continue;
    if (entry.folder) await collectMarkdown(path, out);
    else if (entry.name.endsWith(".md") && path !== JOURNAL_PATH && !entry.name.startsWith("napló-")) out.push(path);
  }
}

export async function searchVault(query: string): Promise<Hit[]> {
  const needle = query.trim().toLowerCase();
  if (!needle) return [];
  const files: string[] = [];
  await collectMarkdown("", files);

  const hits: Hit[] = [];
  for (const path of files) {
    const raw = await api.vaultRead(path);
    if (raw === null) continue;
    const lines = raw.split("\n");
    for (let i = 0; i < lines.length && hits.length < MAX_HITS; i++) {
      if (lines[i].toLowerCase().includes(needle)) {
        hits.push({ path, line: i + 1, text: lines[i].trim() });
      }
      let journalLine = 1;
      for (const session of await loadJournalSessions()) {
        const lines = session.text.split("\n");
        for (let i = 0; i < lines.length && hits.length < MAX_HITS; i++) {
          if (lines[i].toLowerCase().includes(needle)) {
            hits.push({ path: JOURNAL_PATH, line: journalLine + i, text: lines[i].trim() });
          }
        }
        journalLine += lines.length + 3;
        if (hits.length >= MAX_HITS) break;
      }
    }
    if (hits.length >= MAX_HITS) break;
  }
  return hits;
}

export function mountSearch(onOpen: (path: string) => void): HTMLElement {
  const wrap = document.createElement("div");
  wrap.className = "search";
  const input = document.createElement("input");
  input.className = "explorer-input";
  input.placeholder = "keresés a jegyzetekben";
  input.type = "search";
  const results = document.createElement("div");
  results.className = "search-results";
  const progress = document.createElement("div");
  progress.className = "loading-track";
  progress.setAttribute("role", "progressbar");
  progress.setAttribute("aria-label", "Keresés");
  progress.hidden = true;
  progress.append(document.createElement("span"));
  wrap.append(input, progress, results);

  let timer: number | null = null;
  let run = 0;

  const show = async () => {
    const current = ++run;
    results.replaceChildren();
    if (!input.value.trim()) {
      progress.hidden = true;
      return;
    }
    progress.hidden = false;
    try {
      const hits = await searchVault(input.value);
      if (current !== run) return;
      if (hits.length === 0) {
        const none = document.createElement("p");
        none.className = "tree-empty";
        none.textContent = "nincs találat";
        results.append(none);
      }
      for (const hit of hits) {
        const item = document.createElement("button");
        item.className = "search-hit";
        item.type = "button";
        const where = document.createElement("span");
        where.className = "search-where";
        const displayPath = hit.path === JOURNAL_PATH
          ? "Napló"
          : hit.path.startsWith("cats/")
            ? hit.path.slice("cats/".length)
            : hit.path;
        where.textContent = `${displayPath}:${hit.line}`;
        const text = document.createElement("span");
        text.className = "search-text";
        text.textContent = hit.text;
        item.append(where, text);
        item.addEventListener("click", () => onOpen(hit.path));
        results.append(item);
      }
    } catch (error) {
      if (current !== run) return;
      const failure = document.createElement("p");
      failure.className = "tree-empty";
      failure.textContent = `Keresési hiba: ${String(error)}`;
      results.append(failure);
    } finally {
      if (current === run) progress.hidden = true;
    }
  };

  input.addEventListener("input", () => {
    if (timer !== null) window.clearTimeout(timer);
    run++;
    results.replaceChildren();
    progress.hidden = !input.value.trim();
    timer = window.setTimeout(() => void show(), DEBOUNCE_MS);
  });
  input.addEventListener("keydown", (event) => {
    if (event.key === "Escape") {
      run++;
      progress.hidden = true;
      input.value = "";
      results.replaceChildren();
    }
  });

  return wrap;
}
