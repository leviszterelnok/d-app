import "../modules";
import { getViews } from "../core/registry";

/**
 * Az app váza. Egyelőre egy egyszerű nézetváltó; a végleges desktop/mobil
 * felület később külön shell-modulként cserélhető.
 */
export function mountApp(host: HTMLElement): () => void {
  // A belépési képernyő (PIN, bejelentkezés) ezzel eltűnik: a váz csak az app kezdete után jelenik meg.
  const nav = document.createElement("nav");
  nav.className = "shell-nav";
  const content = document.createElement("main");
  content.className = "shell-content";
  host.replaceChildren(nav, content);
  host.className = "shell";

  let cleanup: (() => void) | void;

  const show = (id: string) => {
    const view = getViews().find((v) => v.id === id);
    if (!view) return;
    if (typeof cleanup === "function") cleanup();
    content.replaceChildren();
    cleanup = view.mount(content);
    for (const btn of nav.querySelectorAll("button")) {
      btn.classList.toggle("active", btn.dataset.id === id);
    }
  };

  for (const view of getViews()) {
    const btn = document.createElement("button");
    btn.textContent = view.title;
    btn.dataset.id = view.id;
    btn.addEventListener("click", () => show(view.id));
    nav.append(btn);
  }

  const first = getViews()[0];
  if (first) show(first.id);

  return () => {
    if (typeof cleanup === "function") cleanup();
    cleanup = undefined;
  };
}
