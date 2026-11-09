import { api } from "../../core/api";
import { avatarDataUrl } from "../../core/image";
import { registerView } from "../../core/registry";
import { applyTheme, getActiveThemeId, getThemes, Theme } from "../../core/themes";

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function button(label: string): HTMLButtonElement {
  const btn = el("button", "auth-button");
  btn.textContent = label;
  return btn;
}

function heading(label: string): HTMLHeadingElement {
  const h = el("h2");
  h.textContent = label;
  return h;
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

function themeSection(): HTMLElement {
  const wrap = el("div", "settings-block");
  const list = el("div", "theme-list");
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
  wrap.append(heading("Stílus"), list);
  return wrap;
}

function avatarSection(): HTMLElement {
  const wrap = el("div", "settings-block");
  const img = el("img", "avatar-preview");
  img.alt = "";
  const note = el("p", "auth-note");
  const pick = button("Kép cseréje");
  const useGoogle = button("Google-kép");
  const file = el("input");
  file.type = "file";
  file.accept = "image/*";
  file.hidden = true;
  const row = el("div", "settings-account");
  row.append(img, pick, useGoogle, file);

  async function refresh(): Promise<void> {
    const url = await api.avatarGet().catch(() => null);
    if (url) img.src = url;
    else img.removeAttribute("src");
  }

  pick.addEventListener("click", () => file.click());
  file.addEventListener("change", async () => {
    const chosen = file.files?.[0];
    if (!chosen) return;
    try {
      await api.avatarSet(await avatarDataUrl(chosen));
      note.textContent = "profilkép mentve";
      await refresh();
    } catch (error) {
      note.textContent = String(error);
    }
  });
  useGoogle.addEventListener("click", async () => {
    try {
      await api.avatarSet(null);
      note.textContent = "Google-kép visszaállítva";
      await refresh();
    } catch (error) {
      note.textContent = String(error);
    }
  });

  void refresh();
  wrap.append(heading("Profilkép"), row, note);
  return wrap;
}

function accountSection(): HTMLElement {
  const wrap = el("div", "settings-block");
  const lock = button("Zárolás");
  lock.addEventListener("click", () => location.reload());
  const logout = button("Kijelentkezés");
  logout.addEventListener("click", async () => {
    await api.authLogout();
    location.reload();
  });
  const row = el("div", "settings-account");
  row.append(lock, logout);
  wrap.append(heading("Fiók"), row);
  return wrap;
}

registerView({
  id: "settings",
  title: "Beállítások",
  mount(host) {
    const section = el("section", "settings");
    section.append(themeSection(), avatarSection(), accountSection());
    host.append(section);
  },
});
