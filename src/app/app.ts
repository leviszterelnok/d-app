import "../modules";
import { getViews } from "../core/registry";
import {
  JOURNAL_OPEN_EVENT,
  NAVIGATE_EVENT,
  TASK_CREATE_EVENT,
  TASK_CREATE_OPEN_EVENT,
  WORKSPACE_HOME_EVENT,
} from "../core/events";

/** App shell: navigation, keyboard shortcuts, and the active feature view. */
export function mountApp(host: HTMLElement): () => void {
  // A belépési képernyő (PIN, bejelentkezés) ezzel eltűnik: a váz csak az app kezdete után jelenik meg.
  const nav = document.createElement("nav");
  nav.className = "shell-nav";
  nav.setAttribute("aria-label", "Fő navigáció");
  const brand = document.createElement("div");
  brand.className = "nav-brand";
  const mark = document.createElement("span");
  mark.className = "nav-brand-mark";
  mark.textContent = "D";
  const brandName = document.createElement("span");
  brandName.className = "nav-brand-name";
  brandName.textContent = "D";
  brand.append(mark, brandName);
  const navItems = document.createElement("div");
  navItems.className = "nav-items";
  nav.append(brand, navItems);
  const content = document.createElement("main");
  content.className = "shell-content";
  host.replaceChildren(nav, content);
  host.className = "shell";

  let cleanup: (() => void) | void;
  let activeView: string | null = null;

  const show = (id: string) => {
    if (activeView === id) {
      if (id === "workspace") window.dispatchEvent(new Event(WORKSPACE_HOME_EVENT));
      return;
    }
    const view = getViews().find((v) => v.id === id);
    if (!view) return;
    if (typeof cleanup === "function") cleanup();
    content.replaceChildren();
    cleanup = view.mount(content);
    activeView = id;
    for (const btn of nav.querySelectorAll("button")) {
      const active = btn.dataset.id === id;
      btn.classList.toggle("active", active);
      if (active) btn.setAttribute("aria-current", "page");
      else btn.removeAttribute("aria-current");
    }
    requestAnimationFrame(() => {
      if (activeView !== id) return;
      content.querySelector<HTMLElement>("button:not(:disabled), [tabindex='0']")?.focus({ preventScroll: true });
    });
  };

  const views = getViews();
  const icons: Record<string, string> = {
    workspace: "⌂",
    define: "▤",
    tasks: "✓",
    settings: "⚙",
  };
  for (const view of views) {
    const btn = document.createElement("button");
    btn.className = "nav-item";
    btn.dataset.id = view.id;
    const icon = document.createElement("span");
    icon.className = "nav-icon";
    icon.setAttribute("aria-hidden", "true");
    icon.textContent = icons[view.id] ?? "·";
    const label = document.createElement("span");
    label.className = "nav-label";
    label.textContent = view.title;
    btn.append(icon, label);
    btn.addEventListener("click", () => show(view.id));
    navItems.append(btn);
  }

  const first = views[0];
  if (first) show(first.id);

  const onNavigate = (event: Event) => {
    const id = (event as CustomEvent<string>).detail;
    if (typeof id === "string") show(id);
  };
  const onTaskCreate = (event: Event) => {
    const initialText = (event as CustomEvent<string>).detail;
    show("tasks");
    requestAnimationFrame(() => {
      window.dispatchEvent(new CustomEvent<string>(TASK_CREATE_OPEN_EVENT, { detail: initialText }));
    });
  };
  let awaitingPanelDirection = false;
  const onKey = (event: KeyboardEvent) => {
    if (awaitingPanelDirection) {
      awaitingPanelDirection = false;
      delete document.documentElement.dataset.dPanelDirection;
      if (!event.altKey && !event.ctrlKey && !event.metaKey && /^[hjkl]$/i.test(event.key)) {
        event.preventDefault();
        event.stopImmediatePropagation();
        const direction = event.key.toLowerCase();
        const current = document.activeElement;
        if (!(current instanceof HTMLElement)) return;
        const currentRect = current.getBoundingClientRect();
        const candidates = [...host.querySelectorAll<HTMLElement>(
          "button:not(:disabled), input:not(:disabled), select:not(:disabled), textarea:not(:disabled), [tabindex='0'], [contenteditable='true']",
        )].filter((element) => element !== current && !element.hidden
          && element.offsetWidth > 0 && element.offsetHeight > 0
          && !element.closest("[inert], [aria-hidden='true']"));
        const ranked = candidates.map((element) => {
          const rect = element.getBoundingClientRect();
          const dx = rect.left + rect.width / 2 - (currentRect.left + currentRect.width / 2);
          const dy = rect.top + rect.height / 2 - (currentRect.top + currentRect.height / 2);
          const primary = direction === "h" ? -dx : direction === "l" ? dx : direction === "j" ? dy : -dy;
          const secondary = direction === "h" || direction === "l" ? Math.abs(dy) : Math.abs(dx);
          return { element, primary, score: Math.abs(primary) + secondary * 2 };
        }).filter((item) => item.primary > 0).sort((a, b) => a.score - b.score);
        ranked[0]?.element.focus();
      }
      return;
    }
    if (event.ctrlKey && !event.altKey && !event.metaKey && !event.shiftKey
      && event.key.toLowerCase() === "w") {
      event.preventDefault();
      event.stopImmediatePropagation();
      awaitingPanelDirection = true;
      document.documentElement.dataset.dPanelDirection = "pending";
      return;
    }
    if (event.altKey && !event.ctrlKey && !event.metaKey && event.key === "0") {
      event.preventDefault();
      event.stopImmediatePropagation();
      show("workspace");
      requestAnimationFrame(() => window.dispatchEvent(new Event(JOURNAL_OPEN_EVENT)));
      return;
    }
    if (event.altKey && !event.ctrlKey && !event.metaKey && /^[1-9]$/.test(event.key)) {
      const view = views[Number(event.key) - 1];
      if (view) {
        event.preventDefault();
        event.stopImmediatePropagation();
        show(view.id);
      }
      return;
    }
    if (event.altKey || event.ctrlKey || event.metaKey) return;
    const buttons = [...nav.querySelectorAll<HTMLButtonElement>(".nav-item")];
    const current = buttons.findIndex((button) => button === document.activeElement);
    if (current < 0) return;
    const direction = ({ ArrowUp: "k", ArrowDown: "j", ArrowLeft: "h", ArrowRight: "l" } as Record<string, string>)[event.key]
      ?? event.key.toLowerCase();
    if (["h", "j", "k", "l"].includes(direction)) {
      const rect = buttons[current].getBoundingClientRect();
      const ranked = buttons.filter((button, index) => index !== current).map((button) => {
        const next = button.getBoundingClientRect();
        const dx = next.left + next.width / 2 - (rect.left + rect.width / 2);
        const dy = next.top + next.height / 2 - (rect.top + rect.height / 2);
        const primary = direction === "h" ? -dx : direction === "l" ? dx : direction === "j" ? dy : -dy;
        const secondary = direction === "h" || direction === "l" ? Math.abs(dy) : Math.abs(dx);
        return { button, primary, score: Math.abs(primary) + secondary * 2 };
      }).filter((entry) => entry.primary > 0).sort((a, b) => a.score - b.score);
      if (ranked[0]) {
        event.preventDefault();
        ranked[0].button.focus();
      }
    } else if (event.key === "Home") {
      event.preventDefault();
      buttons[0]?.focus();
    } else if (event.key === "End") {
      event.preventDefault();
      buttons.at(-1)?.focus();
    }
  };
  window.addEventListener(NAVIGATE_EVENT, onNavigate);
  window.addEventListener(TASK_CREATE_EVENT, onTaskCreate);
  window.addEventListener("keydown", onKey, true);

  return () => {
    window.removeEventListener(NAVIGATE_EVENT, onNavigate);
    window.removeEventListener(TASK_CREATE_EVENT, onTaskCreate);
    window.removeEventListener("keydown", onKey, true);
    if (typeof cleanup === "function") cleanup();
    cleanup = undefined;
  };
}
