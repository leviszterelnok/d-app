import { RangeSetBuilder, StateEffect } from "@codemirror/state";
import { Decoration, DecorationSet, EditorView, ViewPlugin, ViewUpdate } from "@codemirror/view";
import { getCM } from "@replit/codemirror-vim";
import { getConfig } from "./config";

/**
 * Szesszió-logika a naplóhoz.
 * - Megnyitáskor: ha a bezárás óta nincs `resumeMin` perc, új szessziót kezd, különben folytatja.
 * - Gépelésnél: ha `idleMin` perce nincs aktivitás, a következő üres sor új szessziót jelöl.
 * Az állapot böngészőnkénti (localStorage), nem Drive-on.
 */

const STORAGE_KEY = "d.session";
const MIN = 60_000;

interface SessionRecord {
  currentStart: number | null;
  lastActiveAt: number;
  lastClosedAt: number | null;
}

const EMPTY: SessionRecord = { currentStart: null, lastActiveAt: 0, lastClosedAt: null };

function storageKey(scope: string): string {
  return scope === "napló.md" ? STORAGE_KEY : `${STORAGE_KEY}:${encodeURIComponent(scope)}`;
}

function read(scope: string): SessionRecord {
  try {
    const raw = localStorage.getItem(storageKey(scope));
    if (!raw) return EMPTY;
    const parsed = JSON.parse(raw) as Partial<SessionRecord>;
    return {
      currentStart: typeof parsed.currentStart === "number" ? parsed.currentStart : null,
      lastActiveAt: typeof parsed.lastActiveAt === "number" ? parsed.lastActiveAt : 0,
      lastClosedAt: typeof parsed.lastClosedAt === "number" ? parsed.lastClosedAt : null,
    };
  } catch {
    return EMPTY;
  }
}

function write(scope: string, record: SessionRecord): void {
  try {
    localStorage.setItem(storageKey(scope), JSON.stringify(record));
  } catch {
    // Tárolás nélkül is működik: ilyenkor minden megnyitás új szessziónak számít.
  }
}

const pad = (n: number) => String(n).padStart(2, "0");

export function sessionHeading(ms: number): string {
  const d = new Date(ms);
  return `## ${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

export interface OpenedSession {
  start: number;
  resumed: boolean;
}

/** Megnyitáskor hívandó. */
export function openSession(scope = "napló.md", now = Date.now()): OpenedSession {
  const rec = read(scope);
  const { resumeMin } = getConfig().session;
  const reference = rec.lastClosedAt ?? rec.lastActiveAt;
  const resumed = rec.currentStart !== null && reference > 0 && now - reference <= resumeMin * MIN;
  const start = resumed && rec.currentStart !== null ? rec.currentStart : now;
  write(scope, { currentStart: start, lastActiveAt: now, lastClosedAt: null });
  return { start, resumed };
}

/** Bezáráskor hívandó (pagehide / unmount). */
export function closeSession(scope = "napló.md", now = Date.now()): void {
  write(scope, { ...read(scope), lastClosedAt: now });
}

/** Minden gépelésnél: visszaadja, hogy kell-e új szessziót kezdeni (volt-e hosszú szünet). */
export function touchSession(scope = "napló.md", now = Date.now()): boolean {
  const rec = read(scope);
  const { idleMin } = getConfig().session;
  const idle = rec.lastActiveAt > 0 && now - rec.lastActiveAt > idleMin * MIN;
  write(scope, { ...rec, lastActiveAt: now, lastClosedAt: null });
  return idle;
}

/** Új szessziót indít (az üres sor megjelölésekor). */
export function startNewSession(scope = "napló.md", now = Date.now()): void {
  write(scope, { ...read(scope), currentStart: now, lastActiveAt: now, lastClosedAt: null });
}

/** Igaz, ha a kurzor a fájl végén, egy üres utolsó soron áll. */
export function atEmptyLastLine(view: EditorView): boolean {
  const { doc, selection } = view.state;
  return selection.main.head === doc.length && doc.line(doc.lines).text.trim() === "";
}

export interface SessionMarker {
  line: number;
  timestamp: string;
  path?: string;
}

const addMarker = StateEffect.define<{ pos: number; timestamp: string; path?: string }>();

function markSessionLines(view: EditorView, markers: { pos: number; timestamp: string }[]): DecorationSet {
  const builder = new RangeSetBuilder<Decoration>();
  const visible = new Map<number, string>();
  for (const marker of markers) {
    const line = view.state.doc.lineAt(marker.pos);
    if (line.text === "") visible.set(line.from, marker.timestamp);
  }
  for (const [pos, timestamp] of [...visible].sort(([a], [b]) => a - b)) {
    builder.add(pos, pos, Decoration.line({
      attributes: { class: "cm-session-line", "data-session-time": timestamp },
    }));
  }
  return builder.finish();
}

/** A szesszió-időbélyegek csak NORMAL módban, üres sorokon jelennek meg. */
export function sessionLines(
  initial: SessionMarker[],
  onChange?: (markers: SessionMarker[]) => void,
) {
  return ViewPlugin.fromClass(
    class {
      decorations: DecorationSet;
      markers: { pos: number; timestamp: string; path?: string }[];
      cm: ReturnType<typeof getCM>;
      onModeChange: (event: { mode: string }) => void;

      constructor(view: EditorView) {
        this.markers = initial
          .filter((marker) => marker.line < view.state.doc.lines)
          .map((marker) => ({
            pos: view.state.doc.line(marker.line + 1).from,
            timestamp: marker.timestamp,
            path: marker.path,
          }));
        this.cm = getCM(view);
        this.onModeChange = (event) => {
          view.scrollDOM.classList.toggle("cm-vim-normal", event.mode === "normal");
        };
        this.cm?.on("vim-mode-change", this.onModeChange);
        view.scrollDOM.classList.toggle("cm-vim-normal", this.cm?.state.vim?.mode === "normal");
        this.decorations = this.buildDecorations(view);
      }

      buildDecorations(view: EditorView): DecorationSet {
        return markSessionLines(view, this.markers);
      }

      update(update: ViewUpdate) {
        if (update.docChanged) {
          this.markers = this.markers
            .map((marker) => ({ ...marker, pos: update.changes.mapPos(marker.pos, -1) }))
            .filter((marker) => marker.pos <= update.state.doc.length);
        }
        for (const transaction of update.transactions) {
          for (const effect of transaction.effects) {
            if (effect.is(addMarker)) this.markers.push(effect.value);
          }
        }
        if (update.docChanged || update.transactions.some((tr) => tr.effects.some((effect) => effect.is(addMarker)))) {
          this.decorations = this.buildDecorations(update.view);
          onChange?.(this.markers.map((marker) => ({
            line: update.state.doc.lineAt(marker.pos).number - 1,
            timestamp: marker.timestamp,
            path: marker.path,
          })));
        }
      }

      destroy() {
        this.cm?.off("vim-mode-change", this.onModeChange);
      }
    },
    { decorations: (plugin) => plugin.decorations },
  );
}

export function addSessionMarker(view: EditorView, timestamp: number, path?: string): void {
  const line = view.state.doc.line(view.state.doc.lines);
  if (line.text !== "") return;
  view.dispatch({
    effects: addMarker.of({ pos: line.from, timestamp: sessionHeading(timestamp).slice(3), path }),
  });
}
