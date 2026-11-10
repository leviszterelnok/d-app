import { getCM, CM5EditorInterface } from "@replit/codemirror-vim";
import { EditorView } from "@codemirror/view";
import { D_COMMAND_PREFIX, DCommand, DEFAULT_CONFIG } from "./config";
import { requestLock, requestTaskCreate } from "./events";
import { addQTask, removeQTasksNamed } from "./tasks";

/**
 * D-parancsok: NORMAL módban az előtag, majd egy konfigurált parancsbillentyű.
 *
 *  - lock     : zárolás (újratöltés, PIN-kérés)
 *  - qtask    : a kurzor alatti szó QTASK-ként (nagybetűvel)
 *  - task     : az aktuális sor TODO-ként
 *  - section  : az aktuális sor szekciócím lesz (`## …`), a megegyező QTASK törlődik
 */

const report = (error: unknown) => console.error("D-parancs hiba", error);

function wordAt(line: string, ch: number): string {
  let start = ch;
  let end = ch;
  while (start > 0 && /\S/.test(line[start - 1])) start--;
  while (end < line.length && /\S/.test(line[end])) end++;
  return line.slice(start, end);
}

let keybinds: Record<string, DCommand> = { ...DEFAULT_CONFIG.keybinds };

function execute(
  command: DCommand,
  cm: CM5EditorInterface,
  view: EditorView,
  actions: { openScratchpad?: () => void },
  setStatus: (status: string) => void,
): void {
  switch (command) {
    case "lock":
      requestLock();
      return;
    case "qtask": {
      const { line, ch } = cm.getCursor();
      const word = wordAt(cm.getLine(line), ch);
      if (!word) {
        setStatus("nincs szó a kurzor alatt");
        return;
      }
      void addQTask(word).then(
        () => setStatus(`QTASK: ${word}`),
        (error: unknown) => {
          report(error);
          setStatus("QTASK mentési hiba");
        },
      );
      return;
    }
    case "task": {
      const text = cm.getLine(cm.getCursor().line).replace(/^\s*(#+|[-*]\s*(\[.\])?)\s*/, "").trim();
      requestTaskCreate(text);
      return;
    }
    case "section": {
      if (view.state.readOnly) {
        setStatus("a fájl csak olvasható");
        return;
      }
      const line = cm.getCursor().line;
      const text = cm.getLine(line);
      const title = text.replace(/^\s*#+\s*/, "").trim();
      if (!title) {
        setStatus("üres sorból nem lehet szekciót készíteni");
        return;
      }
      const from = cm.indexFromPos({ line, ch: 0 });
      const to = from + text.length;
      view.dispatch({ changes: { from, to, insert: `## ${title}` } });
      removeQTasksNamed([title]).catch(report);
      return;
    }
    case "scratchpad":
      if (actions.openScratchpad) actions.openScratchpad();
      else setStatus("a scratchpad nem érhető el ebben a nézetben");
      return;
  }
}

/** A configból kiolvasott billentyűket (újra)köti. Hívható többször is. */
export function applyKeybinds(binds: Record<string, DCommand>): void {
  keybinds = binds;
}

/** The command prefix is intercepted before Vim handles the key. */
export function bindDCommands(
  view: EditorView,
  actions: {
    openScratchpad?: () => void;
    defineSelection?: (from: number, to: number) => void;
    resizeDefinitionSelection?: (from: number, to: number) => void;
  } = {},
): () => void {
  const cm = getCM(view);
  if (!cm) return () => {};
  let awaitingCommand = false;
  let awaitingDefinition = false;
  let clearStatusTimer: number | null = null;

  const setStatus = (status: string) => {
    const vimState = cm.state.vim;
    if (!vimState) return;
    vimState.status = status;
    cm.state.vimPlugin?.updateStatus();
    if (clearStatusTimer !== null) window.clearTimeout(clearStatusTimer);
    if (status) {
      clearStatusTimer = window.setTimeout(() => {
        vimState.status = "";
        cm.state.vimPlugin?.updateStatus();
        clearStatusTimer = null;
      }, 1200);
    }
  };

  const onKeyDown = (event: KeyboardEvent) => {
    if (!(event.target instanceof Node) || !view.contentDOM.contains(event.target)) return;
    const vimState = cm.state.vim;
    const normalMode = vimState && !vimState.insertMode && !vimState.visualMode && !vimState.exMode;
    if (vimState?.visualMode && !event.ctrlKey && !event.metaKey && !event.altKey) {
      if (awaitingDefinition) {
        event.preventDefault();
        event.stopImmediatePropagation();
        awaitingDefinition = false;
        if (event.key === "Escape") {
          setStatus("");
          return;
        }
        if (event.key.toLowerCase() === "d" || event.key.toLowerCase() === "r") {
          const selection = view.state.selection.main;
          const from = Math.min(selection.anchor, selection.head);
          const to = Math.max(selection.anchor, selection.head);
          if (to > from) {
            if (event.key.toLowerCase() === "d") actions.defineSelection?.(from, to);
            else actions.resizeDefinitionSelection?.(from, to);
          }
          setStatus(`${D_COMMAND_PREFIX}${event.key.toLowerCase()}`);
        } else {
          setStatus(`${D_COMMAND_PREFIX}${event.key.toLowerCase()} ?`);
        }
        return;
      }
      if (event.key === D_COMMAND_PREFIX) {
        event.preventDefault();
        event.stopImmediatePropagation();
        awaitingDefinition = true;
        setStatus(`${D_COMMAND_PREFIX}d`);
        return;
      }
    } else {
      awaitingDefinition = false;
    }
    if (!normalMode || event.ctrlKey || event.metaKey || event.altKey) {
      awaitingCommand = false;
      return;
    }
    if (awaitingCommand) {
      event.preventDefault();
      event.stopImmediatePropagation();
      awaitingCommand = false;
      if (event.key === "Escape") {
        setStatus("");
        return;
      }
      const command = keybinds[`${D_COMMAND_PREFIX}${event.key.toLowerCase()}`];
      if (!command) {
        setStatus(`${D_COMMAND_PREFIX}${event.key.toLowerCase()} ?`);
        return;
      }
      setStatus(`${D_COMMAND_PREFIX}${event.key.toLowerCase()}`);
      execute(command, cm, view, actions, setStatus);
      return;
    }
    if (event.key !== D_COMMAND_PREFIX) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    awaitingCommand = true;
    setStatus(D_COMMAND_PREFIX);
  };

  view.dom.addEventListener("keydown", onKeyDown, true);
  return () => {
    view.dom.removeEventListener("keydown", onKeyDown, true);
    if (clearStatusTimer !== null) window.clearTimeout(clearStatusTimer);
  };
}
