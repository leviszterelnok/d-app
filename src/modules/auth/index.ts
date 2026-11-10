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

function frame(host: HTMLElement, children: HTMLElement[]): void {
  const page = el("div", "auth");
  const card = el("div", "auth-card");
  card.append(...children);
  page.append(card);
  host.replaceChildren(page);
}

/** Új PIN: 4–6 számjegy. A már beállított PIN-t 4–12 számjeggyel is el kell fogadni. */
const PIN_FORMAT = /^\d{4,6}$/;
const PIN_VERIFY_FORMAT = /^\d{4,12}$/;
const NEW_PIN_PROMPT = "Állíts be PIN-kódot (4–6 számjegy).";

function showLogin(host: HTMLElement): Promise<void> {
  return new Promise((resolve) => {
    const status = text("p", "", "auth-note");
    const login = button("Bejelentkezés Google-fiókkal");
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
    frame(host, [
      text("h1", "D"),
      text("p", "Jelentkezz be a Google-fiókoddal. Az adatok a saját Drive-odon, a D mappában maradnak.", "auth-note"),
      login,
      status,
    ]);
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
    input.autocomplete = "off";
    input.maxLength = exists ? 12 : 6;

    const account = text("p", email ?? "", "auth-note");
    const prompt = text("p", exists ? "Add meg a PIN-kódodat." : NEW_PIN_PROMPT, "auth-note");
    const status = text("p", "", "auth-note");
    const submit = button(exists ? "Feloldás" : "Tovább");
    // Csak hibás PIN után látszik: új PIN csak friss Google-bejelentkezéssel állítható be.
    const renew = button("Új PIN beállítása (Google)");
    renew.hidden = true;
    renew.addEventListener("click", async () => {
      renew.disabled = true;
      status.textContent = "Böngészőben jelentkezz be újra a Google-fiókoddal…";
      try {
        await api.authLogin();
        await api.pinReset();
        await showPin(host, false, email);
        resolve();
      } catch (error) {
        status.textContent = String(error);
        renew.disabled = false;
      }
    });
    let firstEntry: string | null = null;

    const attempt = async () => {
      const pin = input.value;
      const format = exists ? PIN_VERIFY_FORMAT : PIN_FORMAT;
      if (!format.test(pin)) {
        status.textContent = exists ? "A PIN 4–12 számjegy." : "A PIN 4–6 számjegy legyen.";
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
          renew.hidden = false;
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

    frame(host, [avatar, text("h1", "D"), account, prompt, input, submit, renew, status]);
    input.focus();
  });
}

/** Sorrend: Google-bejelentkezés, utána PIN (létrehozás vagy feloldás). */
export async function ensureSignedIn(host: HTMLElement): Promise<void> {
  let status = await api.authStatus();
  if (!status.signedIn) {
    await showLogin(host);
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
  frame(host, [text("h1", "D"), text("p", message, "auth-note"), retry, reset]);
}
