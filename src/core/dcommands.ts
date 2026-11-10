import { Vim } from "@replit/codemirror-vim";
import { DCommand } from "./config";
import { requestLock } from "./events";
import { addQTask, addTodo, removeQTasksNamed } from "./tasks";

/**
 * D-parancsok (alapértelmezés: dl, dq, dt, ds). Vim normál módban a billentyűsorozat
 * egy ex-parancsra képződik le, a kulcsok a configból jönnek (`keybinds`).
 *
 *  - lock     : zárolás (újratöltés, PIN-kérés)
 *  - qtask    : a kurzor alatti szó QTASK-ként (nagybetűvel)
 *  - task     : az aktuális sor TODO-ként
 *  - section  : az aktuális sor szekciócím lesz (`## …`), a megegyező QTASK törlődik
 */

interface Cursor {
  line: number;
  ch: number;
}

/** A CodeMirror-adapter, amit a vim ex-parancsok kapnak (csak amit használunk). */
interface VimEditor {
  getCursor(): Cursor;
  getLine(line: number): string;
  replaceRange(text: string, from: Cursor, to: Cursor): void;
}

const EX_NAME: Record<DCommand, string> = {
  lock: "dlock",
  qtask: "dqtask",
  task: "dtask",
  section: "dsection",
};

const report = (error: unknown) => console.error("D-parancs hiba", error);

function wordAt(line: string, ch: number): string {
  let start = ch;
  let end = ch;
  while (start > 0 && /\S/.test(line[start - 1])) start--;
  while (end < line.length && /\S/.test(line[end])) end++;
  return line.slice(start, end);
}

let defined = false;
let mapped: string[] = [];

function defineCommands(): void {
  if (defined) return;
  defined = true;

  Vim.defineEx(EX_NAME.lock, EX_NAME.lock, () => requestLock());

  Vim.defineEx(EX_NAME.qtask, EX_NAME.qtask, (cm: VimEditor) => {
    const { line, ch } = cm.getCursor();
    const word = wordAt(cm.getLine(line), ch);
    if (word) addQTask(word).catch(report);
  });

  Vim.defineEx(EX_NAME.task, EX_NAME.task, (cm: VimEditor) => {
    const text = cm.getLine(cm.getCursor().line).replace(/^\s*(#+|[-*]\s*(\[.\])?)\s*/, "").trim();
    if (text) addTodo(text).catch(report);
  });

  Vim.defineEx(EX_NAME.section, EX_NAME.section, (cm: VimEditor) => {
    const line = cm.getCursor().line;
    const text = cm.getLine(line);
    const title = text.replace(/^\s*#+\s*/, "").trim();
    if (!title) return;
    cm.replaceRange(`## ${title}`, { line, ch: 0 }, { line, ch: text.length });
    removeQTasksNamed([title]).catch(report);
  });
}

/** A configból kiolvasott billentyűket (újra)köti. Hívható többször is. */
export function applyKeybinds(binds: Record<string, DCommand>): void {
  defineCommands();
  for (const key of mapped) Vim.unmap(key, "normal");
  mapped = [];
  for (const [key, command] of Object.entries(binds)) {
    Vim.map(key, `:${EX_NAME[command]}<CR>`, "normal");
    mapped.push(key);
  }
}
