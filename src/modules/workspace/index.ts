import { api } from "../../core/api";
import { applyKeybinds } from "../../core/dcommands";
import { createEditor, EditorHandle } from "../../core/editor";
import { ensureConfig, getConfig } from "../../core/config";
import { registerView } from "../../core/registry";
import {
  atEmptyLastLine,
  closeSession,
  openSession,
  sessionHeading,
  sessionLines,
  startNewSession,
  touchSession,
} from "../../core/sessions";
import { headingTitles, removeQTasksNamed } from "../../core/tasks";
import { mountScratch, ScratchPanel } from "./scratch";
import { mountSearch } from "./search";

/**
 * Munkaterület: fájlfa, tabok, szerkesztő.
 * - A fő tab (`napló.md`) mindig az első; minden megnyitáskor új session-időbélyeg kerül a végére.
 * - A többi fájl csak olvasható, külön gombbal szerkeszthető.
 * - A scratchpad egy külön fájl (`scratchpad.md`), gyors jegyzetekhez.
 */

const MAIN_PATH = "napló.md";
const SCRATCH_PATH = "scratchpad.md";
const PROTECTED = new Set([MAIN_PATH, SCRATCH_PATH]);
const SAVE_DELAY_MS = 800;

type TabKind = "main" | "scratch" | "file";

interface Tab {
  readonly path: string;
  readonly kind: TabKind;
  readonly button: HTMLButtonElement;
  readonly pane: HTMLDivElement;
  readonly editor: EditorHandle;
  editing: boolean;
  saveTimer: number | null;
  note: string;
}

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

/** Új szessziós fejléc a fájl végére, üres sor elválasztással. */
function appendHeading(content: string, start: number): string {
  const base = content.trimEnd();
  return `${base ? `${base}\n\n` : ""}${sessionHeading(start)}\n\n`;
}

function labelFor(path: string, kind: TabKind): string {
  if (kind === "main") return "napló";
  if (kind === "scratch") return "scratchpad";
  return path.split("/").pop() ?? path;
}

function mountWorkspace(host: HTMLElement): () => void {
  const tabs: Tab[] = [];
  let active: Tab | null = null;
  let pendingCreate: "file" | "folder" | null = null;

  // --- felület ---
  const explorer = el("aside", "explorer");
  const head = el("div", "explorer-head");
  const title = el("span", "explorer-title");
  title.textContent = "D";
  const addFile = el("button", "tree-action");
  addFile.textContent = "+ fájl";
  const addFolder = el("button", "tree-action");
  addFolder.textContent = "+ mappa";
  head.append(title, addFile, addFolder);

  const newName = el("input", "explorer-input");
  newName.hidden = true;
  newName.placeholder = "név · Enter létrehoz · Esc mégse";
  const tree = el("div", "tree");
  explorer.append(head, newName, tree);

  const tabBar = el("div", "tabs");
  const toolbar = el("div", "tab-tools");
  const editToggle = el("button", "tree-action");
  editToggle.hidden = true;
  const statusLabel = el("span", "tab-status");
  toolbar.append(editToggle, statusLabel);
  const panes = el("div", "panes");
  const main = el("section", "workspace-main");
  main.append(tabBar, toolbar, panes);

  // A napló mellett a scratchpad: asztalin vékony oszlop, mobilon vízszintesen görgethető sáv.
  const split = el("div", "split");
  split.append(main);
  const layout = el("div", "workspace");
  layout.append(explorer, split);
  host.append(layout);

  const search = mountSearch((path) => void openTab(path, "file"));
  explorer.insertBefore(search, tree);

  let scratch: ScratchPanel | null = null;
  void mountScratch().then((panel) => {
    scratch = panel;
    split.append(panel.el);
  });

  // --- tabok ---
  function refreshToolbar(): void {
    const tab = active;
    editToggle.hidden = !tab || tab.kind !== "file";
    editToggle.textContent = tab?.editing ? "mentés és olvasás" : "szerkesztés";
    statusLabel.textContent = tab?.note ?? "";
  }

  function setNote(tab: Tab, message: string): void {
    tab.note = message;
    if (tab === active) statusLabel.textContent = message;
  }

  function setActive(tab: Tab): void {
    active = tab;
    for (const t of tabs) {
      const on = t === tab;
      t.pane.hidden = !on;
      t.button.classList.toggle("active", on);
    }
    refreshToolbar();
    tab.editor.view.focus();
  }

  async function save(tab: Tab): Promise<void> {
    if (tab.saveTimer !== null) {
      window.clearTimeout(tab.saveTimer);
      tab.saveTimer = null;
    }
    try {
      const text = tab.editor.text();
      await api.vaultWrite(tab.path, text);
      // Szekció-cím egyezés esetén a megfelelő QTASK automatikusan törlődik.
      removeQTasksNamed(headingTitles(text)).catch((error) => console.error(error));
      setNote(tab, "mentve");
    } catch (error) {
      setNote(tab, `mentési hiba: ${String(error)}`);
    }
  }

  function queueSave(tab: Tab): void {
    if (tab.saveTimer !== null) window.clearTimeout(tab.saveTimer);
    setNote(tab, "…");
    tab.saveTimer = window.setTimeout(() => {
      tab.saveTimer = null;
      void save(tab);
    }, SAVE_DELAY_MS);
  }

  // Hosszú szünet után az új szessziót a fájl végi, üres soron jelöljük (nem szöveg közepén).
  let pendingSession = false;
  function followSession(tab: Tab): void {
    if (touchSession()) pendingSession = true;
    if (!pendingSession) return;
    const view = tab.editor.view;
    if (!atEmptyLastLine(view)) return;
    pendingSession = false;
    queueMicrotask(() => {
      const end = view.state.doc.length;
      const heading = `${sessionHeading(Date.now())}\n\n`;
      view.dispatch({ changes: { from: end, insert: heading }, selection: { anchor: end + heading.length } });
      startNewSession();
    });
  }

  async function openTab(path: string, kind: TabKind): Promise<void> {
    const existing = tabs.find((t) => t.path === path);
    if (existing) {
      setActive(existing);
      return;
    }

    const original = (await api.vaultRead(path)) ?? "";
    const session = kind === "main" ? openSession() : null;
    const initial = session && !session.resumed ? appendHeading(original, session.start) : original;

    const pane = el("div", "pane");
    pane.hidden = true;
    const button = el("button", "tab");
    const label = el("span", "tab-label");
    label.textContent = labelFor(path, kind);
    button.append(label);
    if (kind !== "main") {
      const close = el("span", "tab-close");
      close.textContent = "×";
      close.addEventListener("click", (event) => {
        event.stopPropagation();
        void closeTab(tab);
      });
      button.append(close);
    }

    const editor = createEditor(
      pane,
      initial,
      () => {
        queueSave(tab);
        if (kind === "main") followSession(tab);
      },
      [sessionLines],
    );
    const tab: Tab = {
      path,
      kind,
      button,
      pane,
      editor,
      editing: kind !== "file",
      saveTimer: null,
      note: "",
    };
    button.addEventListener("click", () => setActive(tab));

    tabs.push(tab);
    tabBar.append(button);
    panes.append(pane);
    editor.setEditable(tab.editing);
    if (initial !== original) void save(tab);
    setActive(tab);
  }

  async function closeTab(tab: Tab): Promise<void> {
    if (tab.kind === "main") return;
    if (tab.saveTimer !== null) await save(tab);
    tab.editor.destroy();
    tab.button.remove();
    tab.pane.remove();
    tabs.splice(tabs.indexOf(tab), 1);
    if (active === tab) {
      active = null;
      const next = tabs[tabs.length - 1];
      if (next) setActive(next);
      else refreshToolbar();
    }
  }

  async function closeTabsUnder(path: string): Promise<void> {
    for (const tab of [...tabs]) {
      if (tab.path === path || tab.path.startsWith(`${path}/`)) await closeTab(tab);
    }
  }

  editToggle.addEventListener("click", () => {
    const tab = active;
    if (!tab || tab.kind !== "file") return;
    tab.editing = !tab.editing;
    tab.editor.setEditable(tab.editing);
    if (!tab.editing) void save(tab);
    refreshToolbar();
    if (tab.editing) tab.editor.view.focus();
  });

  // --- fájlfa ---
  function deleteButton(path: string): HTMLButtonElement {
    const btn = el("button", "tree-del");
    btn.textContent = "×";
    btn.title = "törlés (kétszer kattints)";
    let armed = false;
    btn.addEventListener("click", async () => {
      if (!armed) {
        armed = true;
        btn.textContent = "biztos?";
        window.setTimeout(() => {
          armed = false;
          btn.textContent = "×";
        }, 3000);
        return;
      }
      try {
        await api.vaultDelete(path);
        await closeTabsUnder(path);
        await refreshTree();
      } catch (error) {
        statusLabel.textContent = String(error);
      }
    });
    return btn;
  }

  async function renderTree(dir: string, container: HTMLElement, depth: number): Promise<void> {
    const entries = await api.vaultList(dir);
    container.replaceChildren();
    for (const entry of entries) {
      const path = dir ? `${dir}/${entry.name}` : entry.name;
      const row = el("div", "tree-row");
      row.style.paddingLeft = `${6 + depth * 14}px`;
      const item = el("button", "tree-item");
      item.textContent = `${entry.folder ? "▸" : "·"} ${entry.name}`;
      const children = el("div", "tree-children");
      children.hidden = true;

      item.addEventListener("click", async () => {
        if (!entry.folder) {
          await openTab(path, "file");
          return;
        }
        children.hidden = !children.hidden;
        item.textContent = `${children.hidden ? "▸" : "▾"} ${entry.name}`;
        if (!children.hidden) await renderTree(path, children, depth + 1);
      });

      row.append(item);
      if (!(depth === 0 && PROTECTED.has(path))) row.append(deleteButton(path));
      container.append(row, children);
    }
    if (entries.length === 0 && depth === 0) {
      const empty = el("p", "tree-empty");
      empty.textContent = "Üres. Hozz létre fájlt vagy mappát.";
      container.append(empty);
    }
  }

  async function refreshTree(): Promise<void> {
    await renderTree("", tree, 0);
  }

  function askName(kind: "file" | "folder"): void {
    pendingCreate = kind;
    newName.hidden = false;
    newName.value = "";
    newName.focus();
  }

  newName.addEventListener("keydown", async (event) => {
    if (event.key === "Escape") {
      newName.hidden = true;
      pendingCreate = null;
      return;
    }
    if (event.key !== "Enter" || !pendingCreate) return;
    const raw = newName.value.trim();
    if (!raw) return;
    const kind = pendingCreate;
    newName.hidden = true;
    pendingCreate = null;
    try {
      if (kind === "folder") {
        await api.vaultMkdir(raw);
      } else {
        const path = raw.endsWith(".md") ? raw : `${raw}.md`;
        if ((await api.vaultRead(path)) !== null) {
          statusLabel.textContent = "ilyen nevű fájl már van";
          return;
        }
        await api.vaultWrite(path, "");
        await refreshTree();
        await openTab(path, "file");
        return;
      }
      await refreshTree();
    } catch (error) {
      statusLabel.textContent = String(error);
    }
  });

  addFile.addEventListener("click", () => askName("file"));
  addFolder.addEventListener("click", () => askName("folder"));

  // --- billentyűk: Alt+0 fő tab, Alt+1..9 tabok, Alt+c zárás ---
  function onKey(event: KeyboardEvent): void {
    if (!event.altKey || event.ctrlKey || event.metaKey) return;
    if (event.key === "0") {
      event.preventDefault();
      void openTab(MAIN_PATH, "main");
      return;
    }
    if (event.key === "c") {
      event.preventDefault();
      if (active) void closeTab(active);
      return;
    }
    if (/^[1-9]$/.test(event.key)) {
      const tab = tabs[Number(event.key) - 1];
      if (tab) {
        event.preventDefault();
        setActive(tab);
      }
    }
  }
  window.addEventListener("keydown", onKey);
  const onHide = () => closeSession();
  window.addEventListener("pagehide", onHide);

  // --- indulás ---
  void (async () => {
    try {
      await ensureConfig();
      applyKeybinds(getConfig().keybinds);
      await refreshTree();
      await openTab(MAIN_PATH, "main");
    } catch (error) {
      statusLabel.textContent = `betöltési hiba: ${String(error)}`;
    }
  })();

  return () => {
    window.removeEventListener("keydown", onKey);
    window.removeEventListener("pagehide", onHide);
    closeSession();
    for (const tab of tabs) {
      if (tab.saveTimer !== null) void save(tab);
      tab.editor.destroy();
    }
    scratch?.destroy();
  };
}

registerView({
  id: "workspace",
  title: "Napló",
  mount(host) {
    return mountWorkspace(host);
  },
});
