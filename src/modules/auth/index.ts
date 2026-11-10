import { api } from "../../core/api";
import { requestLock } from "../../core/events";

/**
 * Indítási kapu: Google-bejelentkezés, majd 4–6 számjegyű PIN (első alkalommal beállítás).
 * A Promise csak akkor oldódik meg, ha az app használható.
 */

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function text<K extends keyof HTMLElementTagNameMap>(tag: K, value: string, className?: string): HTMLElementTagNameMap[K] {
  const node = el(tag, className);
  node.textContent = value;
  return node;
}

function button(label: string): HTMLButtonElement {
  return text("button", label, "auth-button");
}

function frame(host: HTMLElement, children: HTMLElement[], step: "google" | "pin"): void {
  const page = el("div", "auth");
  const card = el("div", "auth-card");
  card.dataset.step = step;
  card.append(...children);
  page.append(card);
  host.replaceChildren(page);
}

/** Új PIN: 4–6 számjegy. A már beállított PIN-t 4–12 számjeggyel is el kell fogadni. */
const PIN_FORMAT = /^\d{4,6}$/;
const NEW_PIN_PROMPT = "Állíts be PIN-kódot (4–6 számjegy).";

function showLogin(host: HTMLElement, googleConfigured: boolean): Promise<void> {
  return new Promise((resolve) => {
    const status = text("p", "", "auth-note");
    const login = button("Folytatás Google-lel");
    login.classList.add("auth-primary");
    login.disabled = !googleConfigured;
    login.addEventListener("click", async () => {
      login.disabled = true;
      status.textContent = "Böngészőben folytasd a bejelentkezést…";
      try {
        await api.authLogin();
        resolve();
      } catch (error) {
        status.textContent = String(error);
        login.disabled = false;
      }
    });
    const setup = googleConfigured
      ? text("p", "A folytatáshoz a Google bejelentkezési oldalán engedélyezd a hozzáférést.", "auth-note")
      : text(
          "p",
          "Ehhez a buildhez még nincs Google OAuth-kulcs beállítva. Mentsd el a kulcsokat a ./deploy key set paranccsal, majd készíts új buildet.",
          "auth-note auth-warning",
        );
    frame(host, [
      text("p", "D  /  GOOGLE-FIÓK", "auth-eyebrow"),
      text("h1", "Jó újra látni."),
      text("p", "Jelentkezz be a Google-fiókoddal, hogy megnyisd a saját Drive-odon tárolt jegyzeteidet.", "auth-note"),
      setup,
      login,
      status,
    ], "google");
  });
}

function showPin(host: HTMLElement, exists: boolean, email: string | null): Promise<void> {
  return new Promise((resolve) => {
    const avatar = el("img", "auth-avatar");
    avatar.alt = "";
    avatar.hidden = true;
    api
      .avatarGet()
      .then((url) => {
        if (url) {
          avatar.src = url;
          avatar.hidden = false;
        }
      })
      .catch(() => undefined);

    const input = el("input", "auth-input");
    input.type = "password";
    input.inputMode = "numeric";
    input.autocomplete = exists ? "current-password" : "new-password";
    input.setAttribute("aria-label", "PIN-kód");
    input.maxLength = 6;
    input.pattern = "[0-9]{4,6}";
    input.addEventListener("input", () => {
      const digits = input.value.replace(/[^0-9]/g, "").slice(0, 6);
      if (input.value !== digits) input.value = digits;
    });

    const account = text("p", email ?? "", "auth-note");
    const prompt = text("p", exists ? "Add meg a PIN-kódodat a folytatáshoz." : NEW_PIN_PROMPT, "auth-note");
    const status = text("p", "", "auth-note");
    const submit = button(exists ? "Feloldás" : "Tovább");
    submit.classList.add("auth-primary");
    const reveal = button("PIN megjelenítése");
    reveal.setAttribute("aria-pressed", "false");
    reveal.addEventListener("click", () => {
      const visible = input.type === "password";
      input.type = visible ? "text" : "password";
      reveal.textContent = visible ? "PIN elrejtése" : "PIN megjelenítése";
      reveal.setAttribute("aria-pressed", String(visible));
      input.focus();
    });

    let firstEntry: string | null = null;

    const attempt = async () => {
      const pin = input.value;
      if (!PIN_FORMAT.test(pin)) {
        status.textContent = "A PIN 4–6 számjegy legyen.";
        return;
      }
      submit.disabled = true;
      try {
        if (exists) {
          if (await api.pinVerify(pin)) {
            resolve();
            return;
          }
          status.textContent = "Hibás PIN.";
        } else if (firstEntry === null) {
          firstEntry = pin;
          input.value = "";
          prompt.textContent = "Erősítsd meg a PIN-kódot.";
        } else if (pin === firstEntry) {
          await api.pinSet(pin);
          resolve();
          return;
        } else {
          firstEntry = null;
          input.value = "";
          prompt.textContent = NEW_PIN_PROMPT;
          status.textContent = "A két PIN nem egyezik, kezdd újra.";
        }
      } catch (error) {
        status.textContent = String(error);
      }
      submit.disabled = false;
      input.focus();
    };

    submit.addEventListener("click", () => void attempt());
    input.addEventListener("keydown", (event) => {
      if (event.key === "Enter") void attempt();
    });

    frame(host, [
      avatar,
      text("p", "D  /  BIZTONSÁG", "auth-eyebrow"),
      text("h1", exists ? "Feloldás" : "Új PIN"),
      account,
      prompt,
      input,
      reveal,
      submit,
      status,
    ], "pin");
    input.focus();
  });
}

/** Sorrend: Google-bejelentkezés, utána PIN (létrehozás vagy feloldás). */
export async function ensureSignedIn(host: HTMLElement): Promise<void> {
  let status = await api.authStatus();
  if (!status.signedIn) {
    const info = await api.appInfo();
    await showLogin(host, info.googleConfigured);
    status = await api.authStatus();
  }

  const pin = await api.pinStatus();
  await showPin(host, pin.exists, status.email);
}

/** Hiba esetén (pl. visszavont token) értelmes üzenet és kilépési lehetőség. */
export function showFatal(host: HTMLElement, message: string): void {
  const retry = button("Újrapróbálás");
  retry.addEventListener("click", () => requestLock());
  const reset = button("Kijelentkezés");
  reset.addEventListener("click", async () => {
    await api.authLogout().catch(() => undefined);
    requestLock();
  });
  frame(host, [text("p", "D  /  HIBA", "auth-eyebrow"), text("h1", "Nem sikerült elindítani."), text("p", message, "auth-note"), retry, reset], "google");
}
