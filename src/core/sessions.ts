import { RangeSetBuilder } from "@codemirror/state";
import { Decoration, DecorationSet, EditorView, ViewPlugin, ViewUpdate } from "@codemirror/view";
import { getConfig } from "./config";

/**
 * Szesszió-logika a naplóhoz.
 * - Megnyitáskor: ha a bezárás óta nincs `resumeMin` perc, új szessziót kezd, különben folytatja.
 * - Gépelésnél: ha `idleMin` perce nincs aktivitás, a következő üres sort a fájl végén
 *   új szessziós fejléc követi (a fejléc csak ott kerül be, nem szöveg közepébe).
 * Az állapot böngészőnkénti (localStorage), nem Drive-on.
 */

const STORAGE_KEY = "d.session";
const MIN = 60_000;
const SESSION_LINE = /^## \d{4}-\d{2}-\d{2} \d{2}:\d{2}$/;

interface SessionRecord {
  currentStart: number | null;
  lastActiveAt: number;
  lastClosedAt: number | null;
}

const EMPTY: SessionRecord = { currentStart: null, lastActiveAt: 0, lastClosedAt: null };

function read(): SessionRecord {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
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

function write(record: SessionRecord): void {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(record));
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
export function openSession(now = Date.now()): OpenedSession {
  const rec = read();
  const { resumeMin } = getConfig().session;
  const reference = rec.lastClosedAt ?? rec.lastActiveAt;
  const resumed = rec.currentStart !== null && reference > 0 && now - reference <= resumeMin * MIN;
  const start = resumed && rec.currentStart !== null ? rec.currentStart : now;
  write({ currentStart: start, lastActiveAt: now, lastClosedAt: null });
  return { start, resumed };
}

/** Bezáráskor hívandó (pagehide / unmount). */
export function closeSession(now = Date.now()): void {
  write({ ...read(), lastClosedAt: now });
}

/** Minden gépelésnél: visszaadja, hogy kell-e új szessziót kezdeni (volt-e hosszú szünet). */
export function touchSession(now = Date.now()): boolean {
  const rec = read();
  const { idleMin } = getConfig().session;
  const idle = rec.lastActiveAt > 0 && now - rec.lastActiveAt > idleMin * MIN;
  write({ ...rec, lastActiveAt: now, lastClosedAt: null });
  return idle;
}

/** Új szessziót indít (a fejléc beszúrásakor). */
export function startNewSession(now = Date.now()): void {
  write({ ...read(), currentStart: now, lastActiveAt: now, lastClosedAt: null });
}

/** Igaz, ha a kurzor a fájl végén, egy üres utolsó soron áll. */
export function atEmptyLastLine(view: EditorView): boolean {
  const { doc, selection } = view.state;
  return selection.main.head === doc.length && doc.line(doc.lines).text.trim() === "";
}

const sessionMark = Decoration.line({ class: "cm-session-line" });

function markSessionLines(view: EditorView): DecorationSet {
  const builder = new RangeSetBuilder<Decoration>();
  for (let n = 1; n <= view.state.doc.lines; n++) {
    const line = view.state.doc.line(n);
    if (SESSION_LINE.test(line.text)) builder.add(line.from, line.from, sessionMark);
  }
  return builder.finish();
}

/** A szesszió-fejléceket kiemeli a szerkesztőben (ez a „virtuális sor”). */
export const sessionLines = ViewPlugin.fromClass(
  class {
    decorations: DecorationSet;
    constructor(view: EditorView) {
      this.decorations = markSessionLines(view);
    }
    update(update: ViewUpdate) {
      if (update.docChanged) this.decorations = markSessionLines(update.view);
    }
  },
  { decorations: (plugin) => plugin.decorations },
);
