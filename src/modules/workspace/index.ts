import { api, setPendingUpload } from "../../core/api";
import { applyKeybinds, bindDCommands } from "../../core/dcommands";
import { createEditor, EditorHandle } from "../../core/editor";
import { D_COMMAND_PREFIX, ensureConfig, getConfig } from "../../core/config";
import { JOURNAL_OPEN_EVENT, NAVIGATE_EVENT, WORKSPACE_HOME_EVENT } from "../../core/events";
import { getViews, registerView } from "../../core/registry";
import {
  addSessionMarker,
  atEmptyLastLine,
  closeSession,
  openSession,
  SessionMarker,
  sessionHeading,
  sessionLines,
  startNewSession,
  touchSession,
} from "../../core/sessions";
import { headingTitles, removeQTasksNamed } from "../../core/tasks";
import {
  newScratchId,
  scratchLines,
  scratchMarker,
  scratchMarkerData,
  scratchPath,
  updateScratchPreview,
} from "./scratch";
import {
  CATEGORIES_PATH,
  Definition,
  DefinitionRecord,
  definitionPath,
  definitionRanges,
  loadDefinitions,
  persistDefinitions,
  readDefinition,
  registerDefinition,
  removeDefinition,
  resizeDefinition,
  renameDefinitionPrefix,
  writeDefinition,
} from "./definitions";
import { mountSearch } from "./search";
import {
  composeJournal,
  cacheJournalSnapshot,
  createSessionPath,
  JOURNAL_PATH,
  loadJournalSessions,
  persistJournal,
  syncCachedJournal,
} from "./journal";
import { getCM, Vim } from "@replit/codemirror-vim";
import { EditorView } from "@codemirror/view";

/**
 * Munkaterület: fájlfa, tabok, szerkesztő.
 * - Egyetlen, rögzített naplóbuffer van; az Alt+0 mindig erre vált.
 * - A napló tartalma külön munkamenet-fájlokban tárolódik, és egy szerkesztőben áll össze.
 * - A többi fájl csak olvasható, külön gombbal szerkeszthető.
 * - A scratchpad külön tab, a naplóban csak kattintható első sor-előnézet marad.
 */

const MAIN_PATH = JOURNAL_PATH;
const SAVE_DELAY_MS = 800;
const JOURNAL_SCROLL_KEY = "d:journal-scroll-top";

type TabKind = "main" | "scratch" | "file";
type PendingCreate = "file" | "folder" | "definition" | null;

interface Tab {
  readonly path: string;
  readonly kind: TabKind;
  readonly button: HTMLButtonElement;
  readonly pane: HTMLDivElement;
  readonly editor: EditorHandle;
  readonly unbindDCommands: () => void;
  journalPath: string | null;
  definitionName: string | null;
  definitionReadOnly: boolean;
  editing: boolean;
  saveTimer: number | null;
  note: string;
}

interface PendingWorkspaceSave {
  revision: number;
  kind: TabKind;
  text: string;
  markers: SessionMarker[];
}

const pendingWorkspaceSaves = new Map<string, PendingWorkspaceSave>();
const workspaceSaveQueues = new Map<string, Promise<void>>();
let workspaceSaveRevision = 0;

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function cleanSessionHeadings(content: string): { text: string; markers: SessionMarker[] } {
  const source = content.split("\n");
  const lines: string[] = [];
  const markers: SessionMarker[] = [];
  for (let i = 0; i < source.length; i++) {
    const match = SESSION_MARKER.exec(source[i]);
    if (!match) {
      lines.push(source[i]);
      continue;
    }
    let markerLine = lines.length - 1;
    if (markerLine < 0 || lines[markerLine] !== "") {
      markerLine = lines.length;
      lines.push("");
    }
    let path: string;
    try {
      path = decodeURIComponent(match[1]);
    } catch (error) {
      throw new Error("A napló munkamenet-jelölője sérült.", { cause: error });
    }
    markers.push({ line: markerLine, timestamp: sessionHeading(Number(match[2])).slice(3), path });
    while (i + 1 < source.length && source[i + 1] === "") i++;
  }
  return { text: lines.join("\n"), markers };
}

const SESSION_MARKER = /^<!--d-session:([^:]+):(\d+)-->$/;

function labelFor(path: string, kind: TabKind): string {
  const name = path.split("/").pop() ?? path;
  if (kind === "main") return name.replace(/\.md$/i, "");
  if (kind === "scratch") return "scratchpad";
  return name;
}

function mountWorkspace(host: HTMLElement, initialSurface: "home" | "define" = "home"): () => void {
  const tabs: Tab[] = [];
  let active: Tab | null = null;
  let selectedGroup: string | null = null;
  let pendingCreate: PendingCreate = null;
  const isDefineView = initialSurface === "define";

  // --- felület ---
  const explorer = el("aside", "explorer");
  explorer.hidden = true;
  const head = el("div", "explorer-head");
  const title = el("span", "explorer-title");
  title.textContent = "DEFINE";
  const backToGroups = el("button", "tree-action");
  backToGroups.type = "button";
  backToGroups.textContent = "Mappák";
  backToGroups.hidden = true;
  const addFile = el("button", "tree-action");
  addFile.type = "button";
  addFile.textContent = "+ fájl";
  addFile.disabled = true;
  const addFolder = el("button", "tree-action");
  addFolder.type = "button";
  addFolder.textContent = "+ mappa";
  head.append(backToGroups, title, addFile, addFolder);

  const newName = el("input", "explorer-input");
  newName.setAttribute("aria-label", "Új név");
  newName.hidden = true;
  newName.placeholder = "név";
  const defineFilter = el("input", "define-filter");
  defineFilter.type = "search";
  defineFilter.placeholder = "/ szűrés · Esc törlés";
  defineFilter.setAttribute("aria-label", "Definíciók és kategóriák szűrése");
  defineFilter.hidden = !isDefineView;
  const groupList = el("div", "group-list");
  const tree = el("div", "tree");
  explorer.append(head, newName, defineFilter, groupList, tree);
  defineFilter.addEventListener("input", () => {
    const query = defineFilter.value.trim().toLocaleLowerCase();
    for (const item of groupList.querySelectorAll<HTMLElement>(".category-nav-row")) {
      item.hidden = query !== "" && !item.textContent?.toLocaleLowerCase().includes(query);
    }
    for (const item of tree.querySelectorAll<HTMLElement>(".tree-row")) {
      item.hidden = query !== "" && !item.textContent?.toLocaleLowerCase().includes(query);
    }
  });
  defineFilter.addEventListener("keydown", (event) => {
    if (event.key === "Escape") {
      defineFilter.value = "";
      defineFilter.dispatchEvent(new Event("input"));
      defineFilter.blur();
      (groupList.querySelector<HTMLButtonElement>(".group-nav-item") ?? tree.querySelector<HTMLButtonElement>(".tree-item"))?.focus();
    }
  });

  const tabBar = el("div", "tabs");
  const workspaceHead = el("div", "workspace-head");
  const homeToggle = el("button", "tree-action");
  homeToggle.type = "button";
  homeToggle.textContent = "Főoldal";
  const journalToggle = el("button", "tree-action");
  journalToggle.type = "button";
  journalToggle.textContent = "Napló";
  workspaceHead.append(homeToggle, journalToggle);
  const toolbar = el("div", "tab-tools");
  const editToggle = el("button", "tree-action");
  editToggle.type = "button";
  editToggle.hidden = true;
  const statusLabel = el("span", "tab-status");
  toolbar.append(editToggle, statusLabel);
  const panes = el("div", "panes");
  panes.hidden = true;
  tabBar.hidden = true;
  toolbar.hidden = true;
  const home = el("section", "workspace-home");
  const homeHeader = el("header", "home-header");
  const homeEyebrow = el("p", "home-eyebrow");
  homeEyebrow.textContent = "D  /  NAPLÓ";
  const homeTitle = el("h1", "home-title");
  homeTitle.textContent = "Főoldal";
  const homeNote = el("p", "home-note");
  homeNote.textContent = "";
  const homeActions = el("div", "home-actions");
  const openJournal = el("button", "home-journal");
  openJournal.type = "button";
  openJournal.textContent = "Napló megnyitása";
  openJournal.addEventListener("click", () => {
    void openTab(MAIN_PATH, "main").catch((error) => {
      homeNote.textContent = `napló megnyitási hiba: ${String(error)}`;
    });
  });
  homeActions.append(openJournal, homeNote);
  homeHeader.append(homeEyebrow, homeTitle, homeActions);
  const homeIntro = el("p", "home-intro");
  homeIntro.textContent = "A napló az a hely, ahová minden gondolatod kerülhet.";
  const keyboardHelp = el("details", "home-keyboard");
  const keyboardSummary = el("summary");
  keyboardSummary.textContent = "Billentyűzet";
  const keyboardContent = el("div", "keyboard-help-content");
  keyboardHelp.append(keyboardSummary, keyboardContent);
  home.append(homeHeader, homeIntro, keyboardHelp);
  const defineOverview = el("section", "define-overview");
  const defineTitle = el("h1", "define-title");
  defineTitle.textContent = "Define";
  const defineDescription = el("p", "define-description");
  defineDescription.textContent =
    "Emelj ki egy összefüggő részt a naplódból, és mentsd el Define-ként. A fában rendszerezheted, később pedig külön, olvasható jegyzetként nyithatod meg. Kategóriák között j/k, belépés l vagy Enter, vissza h vagy Backspace, keresés /, új fájl a, új kategória A.";
  defineOverview.append(defineTitle, defineDescription);
  defineOverview.hidden = true;
  const main = el("section", "workspace-main");
  main.append(workspaceHead, home, defineOverview, tabBar, toolbar, panes);

  const layout = el("div", "workspace");
  const loadTrack = el("div", "loading-track");
  loadTrack.setAttribute("role", "progressbar");
  loadTrack.setAttribute("aria-label", "Betöltés");
  loadTrack.hidden = true;
  loadTrack.append(el("span"));
  layout.classList.add("no-explorer");
  layout.append(loadTrack);
  layout.append(explorer, main);
  host.append(layout);

  let loadingCount = 0;
  function beginLoading(): () => void {
    loadingCount++;
    loadTrack.hidden = false;
    layout.setAttribute("aria-busy", "true");
    let ended = false;
    return () => {
      if (ended) return;
      ended = true;
      loadingCount = Math.max(0, loadingCount - 1);
      if (loadingCount === 0) {
        loadTrack.hidden = true;
        layout.removeAttribute("aria-busy");
      }
    };
  }

  function renderKeyboardHelp(): void {
    const makeGroup = (title: string, entries: Array<[string, string]>) => {
      const section = el("section", "keyboard-help-group");
      const heading = el("h3");
      heading.textContent = title;
      const list = el("ul");
      for (const [shortcut, description] of entries) {
        const row = el("li");
        const key = el("kbd");
        key.textContent = shortcut;
        const label = el("span");
        label.textContent = description;
        row.append(key, label);
        list.append(row);
      }
      section.append(heading, list);
      return section;
    };

    const commandLabels: Record<string, string> = {
      lock: "alkalmazás zárolása",
      qtask: "QTASK rögzítése",
      task: "feladat létrehozása",
      section: "szekció létrehozása",
      scratchpad: "scratchpad megnyitása",
    };
    const viewEntries: Array<[string, string]> = [
      ["Alt+0", "napló"],
      ...getViews().map((view, index): [string, string] => [`Alt+${index + 1}`, view.title]),
    ];
    const commandEntries = Object.entries(getConfig().keybinds)
      .map(([key, command]): [string, string] => [
        `${D_COMMAND_PREFIX} + ${key.slice(D_COMMAND_PREFIX.length)}`,
        commandLabels[command] ?? command,
      ]);
    commandEntries.push([`${D_COMMAND_PREFIX} + d`, "kijelölt szöveg Define-ként (Visual módban)"]);
    keyboardContent.replaceChildren(
      makeGroup("Nézetek", viewEntries),
      makeGroup("Parancsok NORMAL módban", commandEntries),
      makeGroup("Define nézet", [
        ["j / k", "következő / előző kategória vagy fájl"],
        ["Enter", "kategória vagy fájl megnyitása"],
        ["h / l", "visszalépés / belépés a kategóriába"],
        ["Backspace", "vissza a kategórialistába"],
        ["/", "kategóriák és fájlok szűrése"],
        ["Esc", "szűrő törlése és visszatérés a listához"],
        ["a / A", "új fájl / új kategória"],
        ["\\r (Visual)", "kijelölt definíció átméretezése"],
      ]),
      makeGroup("Panelek és fülek", [
        ["Ctrl+W, majd h/j/k/l", "fókuszváltás a panelek között"],
        ["Alt+N vagy Alt+←/→", "következő vagy előző szerkesztőfül"],
        ["Alt+C", "aktív fül bezárása"],
      ]),
      makeGroup("Feladatok", [
        ["N", "új feladat"],
        ["j/k vagy ↑/↓", "feladatok közötti mozgás"],
        ["S", "állapotváltás"],
        ["P", "prioritásváltás"],
        ["Enter vagy E", "feladat szerkesztése"],
        ["Space", "kész / folyamatban"],
        ["Delete", "feladat törlése"],
        ["/", "kategórialistára ugrás"],
      ]),
    );
  }

  async function withLoading<T>(action: () => Promise<T>): Promise<T> {
    const finish = beginLoading();
    try {
      return await action();
    } finally {
      finish();
    }
  }

  let homeRequest = 0;
  const treeRequests = new WeakMap<HTMLElement, number>();
  const definitionSaveTimers = new Map<string, number>();
  const pendingDefinitionWrites = new Map<string, Definition[]>();
  const pendingDefinitionDeletes = new Map<string, Set<string>>();
  const sessionMarkersByPath = new Map<string, SessionMarker[]>();
  let pendingDefinition: { tab: Tab; from: number; to: number } | null = null;

  async function flushDefinitionChanges(path: string): Promise<void> {
    const pending = pendingDefinitionWrites.get(path);
    const removed = [...(pendingDefinitionDeletes.get(path) ?? [])];
    if (pending) await persistDefinitions(pending);
    for (const definitionPath of removed) await api.vaultDelete(definitionPath);
    if (pendingDefinitionWrites.get(path) === pending) pendingDefinitionWrites.delete(path);
    const deletions = pendingDefinitionDeletes.get(path);
    for (const definitionPath of removed) deletions?.delete(definitionPath);
    if (deletions?.size === 0) pendingDefinitionDeletes.delete(path);
  }

  const search = mountSearch((path, line) => {
    void openTab(path, path === MAIN_PATH ? "main" : "file").then((tab) => {
      explorer.hidden = true;
      layout.classList.add("no-explorer");
      const targetLine = tab.editor.view.state.doc.line(Math.max(1, Math.min(line, tab.editor.view.state.doc.lines)));
      tab.editor.view.dispatch({
        selection: { anchor: targetLine.from, head: targetLine.to },
        effects: EditorView.scrollIntoView(targetLine.from, { y: "center" }),
      });
      tab.editor.view.focus();
    }).catch((error) => {
      statusLabel.textContent = `fájl megnyitási hiba: ${String(error)}`;
    });
  });
  explorer.insertBefore(search, tree);

  // --- tabok ---
  let openingMainTab: Promise<Tab> | null = null;
  async function openTab(path: string, kind: TabKind, journalPath: string | null = null): Promise<Tab> {
    if (kind !== "main") return createTab(path, kind, journalPath);
    const existing = tabs.find((tab) => tab.path === MAIN_PATH);
    if (existing) {
      existing.definitionReadOnly = false;
      existing.definitionName = null;
      existing.editing = true;
      existing.editor.setEditable(true);
      setActive(existing);
      return existing;
    }
    if (openingMainTab) return openingMainTab;
    openingMainTab = createTab(MAIN_PATH, "main", journalPath);
    try {
      return await openingMainTab;
    } finally {
      openingMainTab = null;
    }
  }

  function refreshToolbar(): void {
    const tab = active;
    editToggle.hidden = !tab || tab.kind !== "file";
    editToggle.textContent = tab?.editing ? "mentés és olvasás" : "szerkesztés";
    statusLabel.textContent = tab?.note ?? "";
  }

  function showEditor(): void {
    home.hidden = true;
    defineOverview.hidden = true;
    tabBar.hidden = false;
    toolbar.hidden = false;
    panes.hidden = false;
  }

  function showHome(): void {
    home.hidden = false;
    defineOverview.hidden = true;
    tabBar.hidden = true;
    toolbar.hidden = true;
    panes.hidden = true;
    explorer.hidden = true;
    layout.classList.add("no-explorer");
    layout.classList.remove("define-view");
    active = null;
  }

  function showDefineBrowser(): void {
    home.hidden = true;
    defineOverview.hidden = false;
    tabBar.hidden = true;
    toolbar.hidden = true;
    panes.hidden = true;
    explorer.hidden = false;
    layout.classList.remove("no-explorer");
    layout.classList.add("define-view");
    active = null;
  }

  homeToggle.addEventListener("click", () => {
    if (isDefineView) {
      window.dispatchEvent(new CustomEvent<string>(NAVIGATE_EVENT, { detail: "workspace" }));
    } else {
      showHome();
    }
  });
  journalToggle.addEventListener("click", () => {
    void openTab(MAIN_PATH, "main").catch((error) => {
      homeNote.textContent = `napló megnyitási hiba: ${String(error)}`;
    });
  });
  const onJournalOpen = () => {
    void openTab(MAIN_PATH, "main").catch((error) => {
      homeNote.textContent = `napló megnyitási hiba: ${String(error)}`;
    });
  };
  const onWorkspaceHome = () => showHome();
  window.addEventListener(JOURNAL_OPEN_EVENT, onJournalOpen);
  window.addEventListener(WORKSPACE_HOME_EVENT, onWorkspaceHome);

  function setNote(tab: Tab, message: string): void {
    tab.note = message;
    if (tab === active) statusLabel.textContent = message;
  }

  function setActive(tab: Tab): void {
    showEditor();
    active = tab;
    tab.pane.classList.remove("pane-enter");
    requestAnimationFrame(() => tab.pane.classList.add("pane-enter"));
    const journalPeer = tab.kind === "scratch"
      ? tabs.find((candidate) => candidate.path === tab.journalPath && candidate.kind === "main")
        ?? tabs.find((candidate) => candidate.path === MAIN_PATH)
        ?? null
      : null;
    panes.classList.toggle("scratch-split", journalPeer !== null);
    for (const t of tabs) {
      const on = t === tab || t === journalPeer;
      t.pane.hidden = !on;
      t.button.classList.toggle("active", t === tab);
    }
    refreshToolbar();
    tab.editor.view.focus();
  }

  async function openDefinition(path: string): Promise<void> {
    await withLoading(async () => {
      const record = await readDefinition(path);
      const tab = await openTab(record.journalPath, "main");
      tab.definitionName = path.slice(`${CATEGORIES_PATH}/`.length, -".json".length);
      tab.definitionReadOnly = true;
      tab.editing = false;
      tab.editor.setEditable(false);
      const from = Math.min(record.from, tab.editor.view.state.doc.length);
      const to = Math.min(Math.max(record.to, from), tab.editor.view.state.doc.length);
      tab.editor.view.dispatch({
        selection: { anchor: from, head: to },
        effects: EditorView.scrollIntoView(from, { y: "center" }),
      });
      setNote(tab, `${tab.definitionName} · csak olvasható · i: szerkesztés`);
      setActive(tab);
    });
  }

  function focusDirection(direction: string): void {
    const focused = document.activeElement;
    const focusedTab = tabs.find((tab) => tab.editor.view.hasFocus);
    if (!focusedTab && focused instanceof HTMLElement && (explorer.contains(focused) || home.contains(focused))) {
      const current = focused.getBoundingClientRect();
      const candidates = [...layout.querySelectorAll<HTMLElement>("button:not(:disabled), input:not(:disabled)")]
        .filter((element) => element !== focused && !element.hidden && element.offsetWidth > 0 && element.offsetHeight > 0);
      const ranked = candidates
        .map((element) => {
          const rect = element.getBoundingClientRect();
          const dx = rect.left + rect.width / 2 - (current.left + current.width / 2);
          const dy = rect.top + rect.height / 2 - (current.top + current.height / 2);
          const primary = direction === "h" ? dx : direction === "l" ? -dx : direction === "j" ? dy : -dy;
          const secondary = direction === "h" || direction === "l" ? Math.abs(dy) : Math.abs(dx);
          return { element, primary, score: Math.abs(primary) + secondary * 2 };
        })
        .filter((entry) => entry.primary > 0)
        .sort((a, b) => a.score - b.score);
      if (ranked[0]) {
        ranked[0].element.focus();
        return;
      }
      if (direction === "l" && active) active.editor.view.focus();
      return;
    }

    if (active && active.editor.view.hasFocus) {
      const visibleEditors = tabs.filter((tab) => !tab.pane.hidden);
      if (visibleEditors.length > 1 && (direction === "h" || direction === "l" || direction === "j" || direction === "k")) {
        const index = visibleEditors.indexOf(active);
        const delta = direction === "h" || direction === "k" ? -1 : 1;
        const next = visibleEditors[(index + delta + visibleEditors.length) % visibleEditors.length];
        setActive(next);
        return;
      }
      if (direction === "h" && !explorer.hidden) {
        const target = groupList.querySelector<HTMLButtonElement>(".group-nav-item.active")
          ?? tree.querySelector<HTMLButtonElement>(".tree-item");
        target?.focus();
        return;
      }
      if ((direction === "j" || direction === "k") && visibleEditors.length === 1 && !explorer.hidden) {
        const target = direction === "j"
          ? tree.querySelector<HTMLButtonElement>(".tree-item")
          : groupList.querySelector<HTMLButtonElement>(".group-nav-item.active");
        target?.focus();
      }
      return;
    }
    if (direction === "l" && active) {
      active.editor.view.focus();
      return;
    }
    if (direction === "h" && !explorer.hidden) {
      (groupList.querySelector<HTMLButtonElement>(".group-nav-item.active")
        ?? tree.querySelector<HTMLButtonElement>(".tree-item"))?.focus();
    }
  }

  async function save(tab: Tab): Promise<void> {
    if (tab.saveTimer !== null) {
      window.clearTimeout(tab.saveTimer);
      tab.saveTimer = null;
    }
    pendingWorkspaceSaves.set(tab.path, {
      revision: ++workspaceSaveRevision,
      kind: tab.kind,
      text: tab.editor.text(),
      markers: sessionMarkersByPath.get(tab.path) ?? [],
    });
    setPendingUpload(tab.path, true);
    try {
      await flushPendingWorkspaceSave(tab.path);
      if (tab.kind === "main") {
        removeQTasksNamed(headingTitles(tab.editor.text())).catch((error) => console.error(error));
      }
      if (!pendingWorkspaceSaves.has(tab.path)) setNote(tab, tab.kind === "main" ? "szinkronizálva" : "mentve");
    } catch (error) {
      setNote(tab, tab.kind === "main"
        ? `helyben mentve · felhőszinkron vár: ${String(error)}`
        : `mentési hiba: ${String(error)}`);
    }
  }

  async function flushPendingWorkspaceSave(path: string): Promise<void> {
    const previous = workspaceSaveQueues.get(path) ?? Promise.resolve();
    const current = previous.catch(() => undefined).then(async () => {
      const pending = pendingWorkspaceSaves.get(path);
      if (!pending) return;
      await withLoading(() => pending.kind === "main"
        ? persistJournal(pending.text, pending.markers)
        : api.vaultWrite(path, pending.text));
      if (pendingWorkspaceSaves.get(path)?.revision === pending.revision) {
        pendingWorkspaceSaves.delete(path);
        setPendingUpload(path, false);
      }
    });
    workspaceSaveQueues.set(path, current);
    try {
      await current;
    } finally {
      if (workspaceSaveQueues.get(path) === current) workspaceSaveQueues.delete(path);
    }
  }

  function queueSave(tab: Tab): void {
    if (tab.saveTimer !== null) window.clearTimeout(tab.saveTimer);
    pendingWorkspaceSaves.set(tab.path, {
      revision: ++workspaceSaveRevision,
      kind: tab.kind,
      text: tab.editor.text(),
      markers: sessionMarkersByPath.get(tab.path) ?? [],
    });
    setPendingUpload(tab.path, true);
    setNote(tab, tab.kind === "main" ? "helyben mentés…" : "…");
    if (tab.kind === "main") {
      const pending = pendingWorkspaceSaves.get(tab.path)!;
      void cacheJournalSnapshot(pending.text, pending.markers).then(() => {
        if (pendingWorkspaceSaves.get(tab.path)?.revision === pending.revision) setNote(tab, "helyben mentve · szinkronizálás…");
      }).catch((error) => setNote(tab, `helyi cache hiba: ${String(error)}`));
    }
    tab.saveTimer = window.setTimeout(() => {
      tab.saveTimer = null;
      void save(tab);
    }, SAVE_DELAY_MS);
  }

  // Hosszú szünet után a következő üres utolsó sor kap vizuális jelölőt.
  const pendingSessions = new Set<string>();
  function followSession(tab: Tab): void {
    if (touchSession(tab.path)) pendingSessions.add(tab.path);
    if (!pendingSessions.has(tab.path)) return;
    const view = tab.editor.view;
    if (!atEmptyLastLine(view)) return;
    pendingSessions.delete(tab.path);
    queueMicrotask(() => {
      const now = Date.now();
      const path = createSessionPath(now);
      addSessionMarker(view, now, path);
      startNewSession(tab.path, now);
      queueSave(tab);
    });
  }

  async function createScratchpad(source: Tab): Promise<void> {
    let journal = source.kind === "main"
      ? source
      : tabs.find((tab) => tab.path === source.journalPath && tab.kind === "main")
        ?? tabs.find((tab) => tab.path === MAIN_PATH);
    if (!journal) {
      await openTab(MAIN_PATH, "main");
      journal = tabs.find((tab) => tab.path === MAIN_PATH);
    }
    if (!journal) return;

    const journalView = journal.editor.view;
    const cursorLine = journalView.state.doc.lineAt(journalView.state.selection.main.head);
    const existing = scratchMarkerData(cursorLine.text);
    if (existing) {
      await openTab(scratchPath(existing.id), "scratch", journal.path);
      return;
    }

    const id = newScratchId();
    const path = scratchPath(id);
    try {
      await withLoading(() => api.vaultWrite(path, ""));
      const view = journalView;
      const line = cursorLine;
      const marker = scratchMarker(id);
      view.dispatch({
        changes: {
          from: line.to,
          insert: line.text ? `\n${marker}` : marker,
        },
        selection: { anchor: line.to + (line.text ? marker.length + 1 : marker.length) },
      });
      await openTab(path, "scratch", journal.path);
    } catch (error) {
      setNote(journal, `scratchpad létrehozási hiba: ${String(error)}`);
    }
  }

  async function createTab(path: string, kind: TabKind, journalPath: string | null = null): Promise<Tab> {
    if (kind === "file" && (path === MAIN_PATH || (path.startsWith("napló-") && path.endsWith(".md")))) {
      throw new Error("A napló a fő nézetben érhető el.");
    }
    const existing = tabs.find((t) => t.path === path);
    if (existing) {
      if (kind === "scratch" && journalPath) existing.journalPath = journalPath;
      if (kind === "main") {
        existing.definitionReadOnly = false;
        existing.definitionName = null;
        existing.editing = true;
        existing.editor.setEditable(true);
      }
      setActive(existing);
      return existing;
    }
    if (kind === "main" && path !== MAIN_PATH && !tabs.some((tab) => tab.path === MAIN_PATH)) {
      await openTab(MAIN_PATH, "main");
    } else if (kind === "file" && !tabs.some((tab) => tab.path === MAIN_PATH)) {
      await openTab(MAIN_PATH, "main");
    }

    const journalSessions = kind === "main" ? await withLoading(loadJournalSessions) : [];
    const stored = kind === "main" ? null : await withLoading(() => api.vaultRead(path));
    if (kind === "scratch" && stored === null) {
      throw new Error("A hivatkozott scratchpad fájl nem található a Drive-on.");
    }
    const session = kind === "main" ? openSession(path) : null;
    if (kind === "main" && session && (!session.resumed || journalSessions.length === 0)) {
      const sessionPath = createSessionPath(session.start);
      journalSessions.push({ path: sessionPath, startedAt: session.start, text: "" });
    }
    const original = kind === "main" ? composeJournal(journalSessions) : stored ?? "";
    const definitions = kind === "main" ? await withLoading(() => loadDefinitions(path)) : [];
    const cleaned = kind === "main" ? cleanSessionHeadings(original) : { text: original, markers: [] };
    if (kind === "main") {
      sessionMarkersByPath.set(path, cleaned.markers);
    }
    let initial = cleaned.text;

    const pane = el("div", "pane");
    if (kind === "scratch") pane.classList.add("scratch-pane");
    pane.hidden = true;
    const button = el("button", "tab");
    const label = el("span", "tab-label");
    label.textContent = labelFor(path, kind);
    button.append(label);
    if (path !== MAIN_PATH) {
      const close = el("span", "tab-close");
      close.textContent = "×";
      close.addEventListener("click", (event) => {
        event.stopPropagation();
        void closeTab(tab).catch((error) => setNote(tab, `bezárási hiba: ${String(error)}`));
      });
      button.append(close);
    }

    const scratchId = kind === "scratch" ? path.slice("scratchpad-".length, -".md".length) : null;
    let editorHandle: EditorHandle | null = null;
    const editor = createEditor(
      pane,
      initial,
      () => {
        queueSave(tab);
        if (kind === "main") followSession(tab);
        if (scratchId) {
          for (const journal of tabs) {
            if (journal.kind === "main" && editorHandle) {
              updateScratchPreview(journal.editor.view, scratchId, editorHandle.text());
            }
          }
        }
      },
      kind === "main"
        ? [
            sessionLines(cleaned.markers, (updated) => sessionMarkersByPath.set(path, updated)),
            definitionRanges(definitions, (updated) => {
              const known = new Set(updated.map((definition) => definition.path));
              const deleted = pendingDefinitionDeletes.get(path) ?? new Set<string>();
              for (const prior of definitions) {
                if (!known.has(prior.path)) deleted.add(prior.path);
              }
              pendingDefinitionDeletes.set(path, deleted);
              definitions.splice(0, definitions.length, ...updated);
              pendingDefinitionWrites.set(path, updated);
              const prior = definitionSaveTimers.get(path);
              if (prior !== undefined) window.clearTimeout(prior);
              definitionSaveTimers.set(path, window.setTimeout(() => {
                definitionSaveTimers.delete(path);
                void withLoading(() => flushDefinitionChanges(path)).catch((error) => {
                  setNote(tab, `definíció mentési hiba: ${String(error)}`);
                });
              }, 350));
            }),
            scratchLines((id) => {
              void openTab(scratchPath(id), "scratch", path).catch((error) => {
                statusLabel.textContent = `scratchpad megnyitási hiba: ${String(error)}`;
              });
            }),
          ]
        : [],
    );
    editorHandle = editor;
    const unbindDCommands = bindDCommands(editor.view, {
      openScratchpad: () => void createScratchpad(tab),
      defineSelection: (from, to) => {
        pendingDefinition = { tab, from, to };
        askName("definition");
      },
      resizeDefinitionSelection: (from, to) => {
        const target = definitions.find((definition) => from <= definition.record.to && to >= definition.record.from);
        if (!target) {
          setNote(tab, "nincs itt átméretezhető definíció");
          return;
        }
        resizeDefinition(editor.view, target.path, from, to);
        setNote(tab, `Definíció átméretezve: ${target.name}`);
      },
    });
    const tab: Tab = {
      path,
      kind,
      button,
      pane,
      editor,
      unbindDCommands,
      journalPath: kind === "scratch" ? journalPath : null,
      definitionName: null,
      definitionReadOnly: false,
      editing: kind !== "file",
      saveTimer: null,
      note: "",
    };
    if (kind === "main") {
      const scrollDOM = editor.view.scrollDOM;
      scrollDOM.addEventListener("scroll", () => {
        try {
          localStorage.setItem(JOURNAL_SCROLL_KEY, String(scrollDOM.scrollTop));
        } catch {
          // A naplópozíció tárolása nem akadályozhatja a szerkesztést.
        }
      }, { passive: true });
    }
    button.addEventListener("click", () => setActive(tab));

    tabs.push(tab);
    tabBar.append(button);
    panes.append(pane);
    editor.setEditable(tab.editing);
    if (scratchId) {
      for (const journal of tabs) {
        if (journal.kind === "main" && updateScratchPreview(journal.editor.view, scratchId, editor.text())) {
          queueSave(journal);
        }
      }
    }
    setActive(tab);
    if (kind === "main") {
      requestAnimationFrame(() => {
        const scrollDOM = editor.view.scrollDOM;
        let savedPosition: number | null = null;
        try {
          const stored = localStorage.getItem(JOURNAL_SCROLL_KEY);
          if (stored !== null && stored.trim() !== "") {
            const parsed = Number(stored);
            if (Number.isFinite(parsed) && parsed >= 0) savedPosition = parsed;
          }
        } catch {
          // Tárolási hiba esetén a napló végére állunk.
        }
        scrollDOM.scrollTop = savedPosition ?? scrollDOM.scrollHeight;
      });
    }
    return tab;
  }

  async function closeTab(tab: Tab): Promise<void> {
    if (tab.path === MAIN_PATH) return;
    if (tab.saveTimer !== null) await save(tab);
    if (tab.kind === "main") closeSession(tab.path);
    const definitionTimer = definitionSaveTimers.get(tab.path);
    if (definitionTimer !== undefined) {
      window.clearTimeout(definitionTimer);
      definitionSaveTimers.delete(tab.path);
    }
    await withLoading(() => flushDefinitionChanges(tab.path));
    tab.unbindDCommands();
    tab.editor.destroy();
    tab.button.remove();
    tab.pane.remove();
    tabs.splice(tabs.indexOf(tab), 1);
    if (active === tab) {
      active = null;
      const next = tabs[tabs.length - 1];
      if (next) setActive(next);
      else refreshToolbar();
    } else if (active?.kind === "scratch") {
      setActive(active);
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
  function deleteButton(path: string, folder: boolean): HTMLButtonElement {
    const btn = el("button", "tree-del");
    btn.type = "button";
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
        if (path.startsWith(`${CATEGORIES_PATH}/`) && folder) {
          const children = await withLoading(() => api.vaultList(path));
          if (children.length > 0) {
            statusLabel.textContent = "Előbb töröld vagy mozgasd ki a kategória tartalmát.";
            return;
          }
        }
        await withLoading(() => api.vaultDelete(path));
        if (path.startsWith(`${CATEGORIES_PATH}/`) && path.endsWith(".json")) {
          for (const tab of tabs) {
            if (tab.kind !== "main") continue;
            removeDefinition(tab.editor.view, path);
            if (tab.definitionName === path.slice(`${CATEGORIES_PATH}/`.length, -".json".length)) {
              tab.definitionName = null;
              tab.definitionReadOnly = false;
              tab.editing = true;
              tab.editor.setEditable(true);
            }
          }
        }
        await closeTabsUnder(path);
        if (path === CATEGORIES_PATH || selectedGroup === path || selectedGroup?.startsWith(`${path}/`)) {
          selectedGroup = null;
          explorer.hidden = true;
          layout.classList.add("no-explorer");
        }
        await refreshTree();
        await refreshDefineBrowser();
      } catch (error) {
        statusLabel.textContent = String(error);
      }
    });
    return btn;
  }

  async function renderTree(dir: string, container: HTMLElement, depth: number): Promise<void> {
    const request = (treeRequests.get(container) ?? 0) + 1;
    treeRequests.set(container, request);
    container.replaceChildren();
    const loading = el("p", "tree-empty loading-copy");
    loading.textContent = "Betöltés…";
    container.append(loading);
    let entries: Awaited<ReturnType<typeof api.vaultList>>;
    try {
      entries = await withLoading(() => api.vaultList(dir));
    } catch (error) {
      if (treeRequests.get(container) === request) {
        container.replaceChildren();
        const failure = el("p", "tree-empty");
        failure.textContent = `Betöltési hiba: ${String(error)}`;
        container.append(failure);
      }
      throw error;
    }
    if (treeRequests.get(container) !== request) return;
    container.replaceChildren();
    for (const entry of entries) {
      const path = dir ? `${dir}/${entry.name}` : entry.name;
      if (depth === 0 && !entry.folder) continue;
      const row = el("div", "tree-row");
      row.style.paddingLeft = `${6 + depth * 14}px`;
      const item = el("button", "tree-item");
      item.type = "button";
      if (depth === 0) item.classList.add("tree-group");
      item.textContent = depth === 0 ? `▸ ${entry.name}` : `${entry.folder ? "▸" : "·"} ${entry.name}`;
      const children = el("div", "tree-children");
      children.hidden = true;

      item.addEventListener("click", async () => {
        try {
          if (!entry.folder) {
            if (path.startsWith(`${CATEGORIES_PATH}/`) && path.endsWith(".json")) {
              await openDefinition(path);
              return;
            }
            await openTab(path, "file");
            return;
          }
          if (path.startsWith(`${CATEGORIES_PATH}/`)) {
            await showGroup(path, entry.name);
            return;
          }
          children.hidden = !children.hidden;
          item.textContent = `${children.hidden ? "▸" : "▾"} ${entry.name}`;
          if (!children.hidden) await renderTree(path, children, depth + 1);
        } catch (error) {
          statusLabel.textContent = `megnyitási hiba: ${String(error)}`;
        }
      });

      row.append(item);
      row.append(deleteButton(path, entry.folder));
      container.append(row, children);
    }
    if (entries.filter((entry) => depth !== 0 || entry.folder).length === 0) {
      const empty = el("p", "tree-empty");
      empty.textContent = depth === 0 ? "Nincs csoport. A + mappa gombbal hozz létre egyet." : "Üres csoport.";
      container.append(empty);
    }
  }

  async function refreshTree(): Promise<void> {
    if (selectedGroup) {
      await renderTree(selectedGroup, tree, 1);
    } else {
      title.textContent = "DEFINE";
      addFile.disabled = true;
      tree.replaceChildren();
      const empty = el("p", "tree-empty");
      empty.textContent = "Válassz egy mappát a fájlok megtekintéséhez.";
      tree.append(empty);
    }
  }

  async function showGroup(path: string, name: string): Promise<void> {
    selectedGroup = path;
    title.textContent = name;
    backToGroups.hidden = false;
    addFile.disabled = false;
    explorer.hidden = false;
    layout.classList.remove("no-explorer");
    for (const item of groupList.querySelectorAll<HTMLButtonElement>(".group-nav-item")) item.classList.toggle("active", item.dataset.path === path);
    await renderTree(path, tree, 1);
  }

  async function refreshDefineBrowser(): Promise<void> {
    if (!isDefineView) return;
    const request = ++homeRequest;
    groupList.replaceChildren();
    try {
      await renderCategoryList(CATEGORIES_PATH, 0, request);
      if (request !== homeRequest) return;
      if (isDefineView && !selectedGroup) await refreshTree();
    } catch (error) {
      if (request !== homeRequest) return;
      groupList.replaceChildren();
      if (isDefineView) {
        const failure = el("p", "tree-empty");
        failure.textContent = `Betöltési hiba: ${String(error)}`;
        groupList.append(failure);
      } else {
        homeNote.textContent = `Drive-tartalom betöltési hiba: ${String(error)}`;
      }
    }
  }

  async function renderCategoryList(path: string, depth: number, request: number): Promise<void> {
    const entries = await withLoading(() => api.vaultList(path));
    if (request !== homeRequest) return;
    for (const entry of entries.filter((value) => value.folder)) {
      const childPath = `${path}/${entry.name}`;
      const row = el("div", "category-nav-row");
      row.style.paddingLeft = `${depth * 10}px`;
      const select = el("button", "group-nav-item");
      select.type = "button";
      select.textContent = entry.name;
      select.dataset.path = childPath;
      select.classList.toggle("active", selectedGroup === childPath);
      select.addEventListener("click", () => {
        void showGroup(childPath, entry.name).catch((error) => {
          homeNote.textContent = `kategória betöltési hiba: ${String(error)}`;
        });
      });
      const rename = el("button", "tree-action category-rename");
      rename.type = "button";
      rename.textContent = "✎";
      rename.title = "Kategória átnevezése";
      const editor = el("input", "category-edit");
      editor.hidden = true;
      editor.value = entry.name;
      editor.setAttribute("aria-label", `Kategória átnevezése: ${entry.name}`);
      const commitRename = async () => {
        const next = editor.value.trim();
        if (!next || next === entry.name) {
          editor.hidden = true;
          select.hidden = false;
          rename.hidden = false;
          return;
        }
        if (next.includes("/") || next === "." || next === "..") {
          statusLabel.textContent = "A kategórianév egyetlen útvonalrész legyen.";
          return;
        }
        try {
          const siblings = await withLoading(() => api.vaultList(path));
          if (siblings.some((sibling) => sibling.folder && sibling.name === next)) {
            statusLabel.textContent = `Már van ilyen nevű kategória: ${next}`;
            return;
          }
          await withLoading(() => api.vaultRename(childPath, next));
          if (selectedGroup === childPath || selectedGroup?.startsWith(`${childPath}/`)) {
            selectedGroup = `${path}/${next}${selectedGroup.slice(childPath.length)}`;
          }
          const oldPrefix = `${childPath}/`;
          const nextPrefix = `${path}/${next}/`;
          for (const tab of tabs) {
            if (tab.kind === "main") renameDefinitionPrefix(tab.editor.view, oldPrefix, nextPrefix);
            const oldNamePrefix = oldPrefix.slice(`${CATEGORIES_PATH}/`.length);
            if (tab.definitionName?.startsWith(oldNamePrefix)) {
              tab.definitionName = `${nextPrefix.slice(`${CATEGORIES_PATH}/`.length)}${tab.definitionName.slice(oldNamePrefix.length)}`;
            }
          }
          await refreshDefineBrowser();
        } catch (error) {
          statusLabel.textContent = `átnevezési hiba: ${String(error)}`;
        }
      };
      rename.addEventListener("click", () => {
        select.hidden = true;
        rename.hidden = true;
        editor.hidden = false;
        editor.focus();
        editor.select();
      });
      editor.addEventListener("keydown", (event) => {
        if (event.key === "Escape") {
          editor.hidden = true;
          select.hidden = false;
          rename.hidden = false;
        } else if (event.key === "Enter") {
          void commitRename();
        }
      });
      row.append(select, rename, editor);
      groupList.append(row);
      await renderCategoryList(childPath, depth + 1, request);
    }
  }

  function askName(kind: Exclude<PendingCreate, null>): void {
    if (kind === "file" && !selectedGroup) {
      statusLabel.textContent = "Előbb válassz egy mappát.";
      return;
    }
    pendingCreate = kind;
    newName.type = "text";
    newName.hidden = false;
    newName.value = "";
    newName.placeholder = kind === "definition"
      ? "kategória/név"
      : kind === "folder" && !selectedGroup
        ? "kategória/alkategória"
        : "név";
    explorer.hidden = false;
    layout.classList.remove("no-explorer");
    newName.focus();
  }

  backToGroups.addEventListener("click", () => {
    selectedGroup = null;
    title.textContent = "DEFINE";
    addFile.disabled = true;
    backToGroups.hidden = true;
    for (const item of groupList.querySelectorAll<HTMLButtonElement>(".group-nav-item")) {
      item.classList.remove("active");
    }
    void refreshTree();
  });

  newName.addEventListener("keydown", async (event) => {
    if (event.key === "Escape") {
      newName.hidden = true;
      if (pendingDefinition) {
        const { tab } = pendingDefinition;
        const cm = getCM(tab.editor.view);
        if (cm) Vim.handleKey(cm, "<Esc>", "user");
        tab.editor.view.focus();
      }
      pendingDefinition = null;
      pendingCreate = null;
      return;
    }
    if (event.key !== "Enter" || !pendingCreate) return;
    const raw = newName.value.trim();
    if (!raw) return;
    const kind = pendingCreate;
    if (raw === "." || raw === ".." || (kind === "file" && /[/\\]/.test(raw))) {
      statusLabel.textContent = "Adj meg egy egyszerű nevet, útvonal nélkül.";
      return;
    }
    newName.hidden = true;
    pendingCreate = null;
    try {
      if (kind === "definition") {
        const selected = pendingDefinition;
        if (!selected || selected.to <= selected.from) throw new Error("Nincs érvényes visual kijelölés.");
        const segments = raw.split("/");
        if (segments.length < 2) {
          throw new Error("Adj meg elérési utat is: kategória/név.");
        }
        if (segments.some((segment) => !/^[\p{L}\p{N}_. -]+$/u.test(segment) || segment === "." || segment === "..")) {
          throw new Error("Az útvonal elemei csak betűket, számokat, szóközt, pontot, kötőjelet és aláhúzást tartalmazhatnak.");
        }
        const name = segments.join("/");
        const path = definitionPath(name);
        const record: DefinitionRecord = {
          journalPath: selected.tab.path,
          from: selected.from,
          to: selected.to,
        };
        await withLoading(() => writeDefinition(name, record));
        registerDefinition(selected.tab.editor.view, { path, name, record });
        pendingDefinition = null;
        const cm = getCM(selected.tab.editor.view);
        if (cm) Vim.handleKey(cm, "<Esc>", "user");
        setNote(selected.tab, `Define mentve: ${name}`);
        await refreshDefineBrowser();
        setActive(selected.tab);
      } else if (kind === "folder") {
        const categoryPath = raw.split("/").map((part) => part.trim()).filter(Boolean).join("/");
        if (!categoryPath || categoryPath.split("/").some((part) => part === "." || part === "..")) {
          throw new Error("Érvénytelen kategóriaútvonal.");
        }
        const path = selectedGroup && raw.indexOf("/") === -1
          ? `${selectedGroup}/${categoryPath}`
          : `${CATEGORIES_PATH}/${categoryPath}`;
        await withLoading(() => api.vaultMkdir(path));
      } else {
        const fileName = raw.endsWith(".md") ? raw : `${raw}.md`;
        const path = selectedGroup ? `${selectedGroup}/${fileName}` : fileName;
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
      await refreshDefineBrowser();
    } catch (error) {
      statusLabel.textContent = String(error);
      if (kind === "definition") {
        pendingCreate = "definition";
        newName.hidden = false;
        newName.focus();
      }
    }
  });

  addFile.addEventListener("click", () => askName("file"));
  addFolder.addEventListener("click", () => askName("folder"));

  // --- billentyűk: Alt+0 fő napló, Alt+n/nyilak buffer, Alt+c bezárás ---
  let awaitingWindowDirection = false;
  function onKey(event: KeyboardEvent): void {
    const target = event.target;
    const insideEditor = active?.editor.view.contentDOM.contains(target as Node) ?? false;
    const insideInput = target instanceof HTMLInputElement || target instanceof HTMLTextAreaElement
      || target instanceof HTMLSelectElement;
    if (!insideInput && !insideEditor && !event.altKey && !event.ctrlKey && !event.metaKey
      && target instanceof HTMLElement) {
      const focusedSidebarItem = target.closest<HTMLElement>(".group-nav-item, .tree-item, .tree-action");
      if (focusedSidebarItem && explorer.contains(focusedSidebarItem)) {
        const direction = ({ ArrowUp: "k", ArrowDown: "j", ArrowLeft: "h", ArrowRight: "l" } as Record<string, string>)[event.key]
          ?? event.key.toLowerCase();
        if (["h", "j", "k", "l"].includes(direction)) {
          const current = focusedSidebarItem.getBoundingClientRect();
          const candidates = [...explorer.querySelectorAll<HTMLElement>("button:not(:disabled)")]
            .filter((element) => !element.hidden && element.offsetWidth > 0 && element.offsetHeight > 0 && element !== focusedSidebarItem);
          const ranked = candidates.map((element) => {
            const rect = element.getBoundingClientRect();
            const dx = rect.left + rect.width / 2 - (current.left + current.width / 2);
            const dy = rect.top + rect.height / 2 - (current.top + current.height / 2);
            const primary = direction === "h" ? -dx : direction === "l" ? dx : direction === "j" ? dy : -dy;
            const secondary = direction === "h" || direction === "l" ? Math.abs(dy) : Math.abs(dx);
            return { element, primary, score: Math.abs(primary) + secondary * 2 };
          }).filter((entry) => entry.primary > 0).sort((a, b) => a.score - b.score);
          if (ranked[0]) {
            event.preventDefault();
            ranked[0].element.focus();
            return;
          }
        }
      }
    }
    if (isDefineView && !insideInput && !insideEditor && !event.ctrlKey && !event.metaKey && !event.altKey) {
      const focusedItem = target instanceof HTMLElement ? target.closest<HTMLElement>(".group-nav-item, .tree-item") : null;
      const inGroups = focusedItem?.classList.contains("group-nav-item") ?? false;
      const currentList = inGroups ? groupList : tree;
      const currentSelector = inGroups ? ".group-nav-item" : ".tree-item";
      const items = [...currentList.querySelectorAll<HTMLButtonElement>(`${currentSelector}:not(:disabled)`)]
        .filter((button) => !button.hidden && button.offsetWidth > 0 && button.offsetHeight > 0);
      const currentIndex = focusedItem ? items.indexOf(focusedItem as HTMLButtonElement) : -1;
      if (event.key === "/") {
        event.preventDefault();
        defineFilter.focus();
        return;
      }
      if ((event.key === "j" || event.key === "k") && items.length) {
        event.preventDefault();
        const next = currentIndex < 0 ? 0 : (currentIndex + (event.key === "j" ? 1 : -1) + items.length) % items.length;
        items[next]?.focus();
        return;
      }
      if (event.key === "h" && inGroups && selectedGroup) {
        event.preventDefault();
        backToGroups.click();
        return;
      }
      if (event.key === "l" && inGroups && focusedItem) {
        event.preventDefault();
        focusedItem.click();
        requestAnimationFrame(() => tree.querySelector<HTMLButtonElement>(".tree-item")?.focus());
        return;
      }
      if (event.key === "Backspace" && selectedGroup) {
        event.preventDefault();
        backToGroups.click();
        return;
      }
      if (event.key === "a" && addFile.disabled === false) {
        event.preventDefault();
        addFile.click();
        return;
      }
      if (event.key === "A") {
        event.preventDefault();
        addFolder.click();
        return;
      }
    }
    if (awaitingWindowDirection) {
      awaitingWindowDirection = false;
      if (!insideInput && /^[hjkl]$/i.test(event.key)) {
        event.preventDefault();
        event.stopImmediatePropagation();
        focusDirection(event.key.toLowerCase());
        return;
      }
    }
    if (event.key.startsWith("Arrow") && target instanceof HTMLElement) {
      const direction = event.key.slice(5).toLowerCase();
      const selector = target.closest(".group-nav-item, .tree-item");
      if (selector && (explorer.contains(selector) || home.contains(selector))) {
        const scope = selector.classList.contains("group-nav-item") ? groupList : tree;
        const itemSelector = selector.classList.contains("group-nav-item") ? ".group-nav-item" : ".tree-item";
        const candidates = [...scope.querySelectorAll<HTMLButtonElement>(`${itemSelector}:not(:disabled)`)]
          .filter((button) => !button.hidden && button.offsetWidth > 0 && button.offsetHeight > 0);
        const current = candidates.indexOf(selector as HTMLButtonElement);
        const delta = direction === "down" || direction === "right" ? 1 : -1;
        if (current >= 0 && candidates.length > 1) {
          event.preventDefault();
          candidates[(current + delta + candidates.length) % candidates.length]?.focus();
          return;
        }
      }
    }
    if (event.ctrlKey && !event.altKey && !event.metaKey && event.key.toLowerCase() === "w" && !insideInput) {
      event.preventDefault();
      event.stopImmediatePropagation();
      awaitingWindowDirection = true;
      return;
    }
    if (event.key === "i" && !event.altKey && !event.ctrlKey && !event.metaKey
      && active?.definitionReadOnly && insideEditor) {
      const vimState = getCM(active.editor.view)?.state.vim;
      if (vimState && !vimState.insertMode && !vimState.visualMode && !vimState.exMode) {
        active.definitionReadOnly = false;
        active.editing = true;
        active.editor.setEditable(true);
        setNote(active, `${active.definitionName ?? "Define"} · szerkesztés`);
      }
    }
    if (!event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
    if (event.key === "0") {
      event.preventDefault();
      event.stopImmediatePropagation();
      void openTab(MAIN_PATH, "main");
      return;
    }
    if (event.key.toLowerCase() === "c") {
      event.preventDefault();
      if (active && active.path !== MAIN_PATH) {
        void closeTab(active).catch((error) => {
          if (active) setNote(active, `bezárási hiba: ${String(error)}`);
        });
      } else if (active?.path === MAIN_PATH) {
        statusLabel.textContent = "A fő naplótab mindig nyitva marad.";
      }
      return;
    }
    if (event.key.toLowerCase() === "n" || event.key === "ArrowRight" || event.key === "ArrowLeft") {
      if (tabs.length < 2) return;
      event.preventDefault();
      const current = active ? tabs.indexOf(active) : -1;
      const delta = event.key === "ArrowLeft" ? -1 : 1;
      const next = current < 0
        ? (delta < 0 ? tabs.length - 1 : 0)
        : (current + delta + tabs.length) % tabs.length;
      setActive(tabs[next]);
      return;
    }
  }
  window.addEventListener("keydown", onKey, true);
  const onHide = () => {
    for (const tab of tabs) {
      if (tab.kind === "main") closeSession(tab.path);
      if (tab.saveTimer !== null) void save(tab);
      if (pendingDefinitionWrites.has(tab.path) || pendingDefinitionDeletes.has(tab.path)) {
        void flushDefinitionChanges(tab.path).catch((error) => console.error("definíció mentési hiba", error));
      }
    }
  };
  const retryPendingSaves = () => {
    void syncCachedJournal().catch((error) => console.error("helyi naplócache szinkronizálása sikertelen", error));
    for (const path of pendingWorkspaceSaves.keys()) {
      setPendingUpload(path, true);
      void flushPendingWorkspaceSave(path).catch((error) => console.error("feltöltés újrapróbálása sikertelen", error));
    }
  };
  window.addEventListener("pagehide", onHide);
  window.addEventListener("online", retryPendingSaves);

  // --- indulás ---
  void (async () => {
    try {
      await ensureConfig();
      applyKeybinds(getConfig().keybinds);
      renderKeyboardHelp();
      if (isDefineView) showDefineBrowser();
      await withLoading(() => api.vaultMkdir(CATEGORIES_PATH));
      retryPendingSaves();
      await refreshDefineBrowser();
    } catch (error) {
      const message = `betöltési hiba: ${String(error)}`;
      if (isDefineView) statusLabel.textContent = message;
      else homeNote.textContent = message;
    }
  })();

  return () => {
    window.removeEventListener("keydown", onKey, true);
    window.removeEventListener(JOURNAL_OPEN_EVENT, onJournalOpen);
    window.removeEventListener(WORKSPACE_HOME_EVENT, onWorkspaceHome);
    window.removeEventListener("pagehide", onHide);
    window.removeEventListener("online", retryPendingSaves);
    for (const tab of tabs) {
      if (tab.kind === "main") closeSession(tab.path);
      if (tab.saveTimer !== null) void save(tab);
      const timer = definitionSaveTimers.get(tab.path);
      if (timer !== undefined) {
        window.clearTimeout(timer);
        definitionSaveTimers.delete(tab.path);
      }
      if (pendingDefinitionWrites.has(tab.path) || pendingDefinitionDeletes.has(tab.path)) {
        void flushDefinitionChanges(tab.path).catch((error) => console.error("definíció mentési hiba", error));
      }
      tab.unbindDCommands();
      tab.editor.destroy();
    }
  };
}

registerView({
  id: "workspace",
  title: "Főoldal",
  mount(host) {
    return mountWorkspace(host);
  },
});

registerView({
  id: "define",
  title: "Define",
  mount(host) {
    return mountWorkspace(host, "define");
  },
});
