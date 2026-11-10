import { api } from "../../core/api";
import { avatarDataUrl } from "../../core/image";
import { registerView } from "../../core/registry";
import { applyTheme, getActiveThemeId, getThemes, Theme } from "../../core/themes";
import { D_COMMANDS, DCommand, Config, getConfig, saveConfig } from "../../core/config";
import { applyKeybinds } from "../../core/dcommands";
import { requestLock } from "../../core/events";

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
  lock.addEventListener("click", () => requestLock());
  const logout = button("Kijelentkezés");
  logout.addEventListener("click", async () => {
    await api.authLogout();
    requestLock();
  });
  const row = el("div", "settings-account");
  row.append(lock, logout);
  wrap.append(heading("Fiók"), row);
  return wrap;
}

function numberInput(value: number, label: string): HTMLLabelElement {
  const wrap = el("label", "config-field");
  const span = el("span");
  span.textContent = label;
  const input = el("input");
  input.type = "number";
  input.min = "1";
  input.value = String(value);
  input.dataset.role = "value";
  wrap.append(span, input);
  return wrap;
}

/** Billentyűk (D-parancsok) és szesszió-időzítések. A mentés a Drive-ra íródik (config.json). */
function configSection(): HTMLElement {
  const wrap = el("div", "settings-block");
  const current = getConfig();
  const list = el("div", "keybind-list");
  const status = el("p", "auth-note");

  const addRow = (key: string, command: DCommand) => {
    const row = el("div", "keybind-row");
    const keyInput = el("input");
    keyInput.value = key;
    keyInput.maxLength = 2;
    keyInput.dataset.role = "key";
    keyInput.placeholder = "dx";
    const select = el("select");
    for (const option of D_COMMANDS) {
      const opt = el("option");
      opt.value = option;
      opt.textContent = option;
      opt.selected = option === command;
      select.append(opt);
    }
    const del = el("button", "tree-del");
    del.textContent = "×";
    del.addEventListener("click", () => row.remove());
    row.append(keyInput, select, del);
    list.append(row);
  };

  for (const [key, command] of Object.entries(current.keybinds)) addRow(key, command);

  const add = button("+ billentyű");
  add.addEventListener("click", () => addRow("d", D_COMMANDS[0]));

  const session = el("div", "config-row");
  session.append(
    numberInput(current.session.resumeMin, "újranyitás-ablak (perc)"),
    numberInput(current.session.idleMin, "új szesszió szünet után (perc)"),
  );

  const save = button("Mentés");
  save.addEventListener("click", async () => {
    const binds: Record<string, DCommand> = {};
    for (const row of list.querySelectorAll<HTMLElement>(".keybind-row")) {
      const key = row.querySelector<HTMLInputElement>("input")?.value.trim().toLowerCase() ?? "";
      const command = row.querySelector("select")?.value as DCommand | undefined;
      if (!/^d[a-z]$/.test(key) || !command) {
        status.textContent = `érvénytelen billentyű: "${key}" (dx alakú legyen)`;
        return;
      }
      binds[key] = command;
    }
    const values = [...session.querySelectorAll<HTMLInputElement>("input")].map((i) => Number(i.value));
    if (values.some((v) => !(v > 0))) {
      status.textContent = "az időzítések pozitív számok legyenek";
      return;
    }
    const next: Config = {
      keybinds: binds,
      session: { resumeMin: values[0], idleMin: values[1] },
    };
    try {
      await saveConfig(next);
      applyKeybinds(next.keybinds);
      status.textContent = "konfig mentve";
    } catch (error) {
      status.textContent = String(error);
    }
  });

  const row = el("div", "settings-account");
  row.append(add, save);
  wrap.append(heading("D-parancsok és szesszió"), list, row, session, status);
  return wrap;
}

registerView({
  id: "settings",
  title: "Beállítások",
  mount(host) {
    const section = el("section", "settings");
    section.append(themeSection(), avatarSection(), configSection(), accountSection());
    host.append(section);
  },
});
