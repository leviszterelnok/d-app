import { applyTheme, getActiveThemeId, getThemes, Theme } from "../../core/themes";
import { registerView } from "../../core/registry";
import { api } from "../../core/api";

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function themeCard(theme: Theme, active: boolean, onPick: () => void): HTMLButtonElement {
  const card = el("button", "theme-option");
  card.dataset.id = theme.id;
  card.setAttribute("aria-pressed", String(active));

  const name = el("span");
  name.textContent = theme.name;

  const swatches = el("div", "theme-swatches");
  for (const color of [theme.colors.bg, theme.colors.surface, theme.colors.text, theme.colors.accent]) {
    const chip = el("span");
    chip.style.background = color;
    swatches.append(chip);
  }

  card.append(name, swatches);
  card.addEventListener("click", onPick);
  return card;
}

registerView({
  id: "settings",
  title: "Beállítások",
  mount(host) {
    const section = el("section", "settings");
    const heading = el("h2");
    heading.textContent = "Stílus";
    const list = el("div", "theme-list");
    const account = el("div", "settings-account");
    const lock = el("button", "auth-button");
    lock.textContent = "Zárolás";
    lock.addEventListener("click", () => location.reload());
    const logout = el("button", "auth-button");
    logout.textContent = "Kijelentkezés";
    logout.addEventListener("click", async () => {
      await api.authLogout();
      location.reload();
    });
    account.append(lock, logout);

    section.append(heading, list, account);
    host.append(section);

    const render = () => {
      const active = getActiveThemeId();
      list.replaceChildren(
        ...getThemes().map((theme) =>
          themeCard(theme, theme.id === active, () => {
            applyTheme(theme.id);
            render();
          }),
        ),
      );
    };
    render();
  },
});
