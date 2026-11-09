import { api } from "../../core/api";

/**
 * Indítási kapu: főjelszó (első indításkor beállítás, utána feloldás), Google-bejelentkezés,
 * majd PIN (létrehozás vagy ellenőrzés). A Promise csak akkor oldódik meg, ha az app használható.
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

function secretField(placeholder: string): HTMLInputElement {
  const input = el("input", "auth-input");
  input.type = "password";
  input.autocomplete = "off";
  input.placeholder = placeholder;
  return input;
}

const MIN_MASTER = 8;
const PIN_FORMAT = /^\d{4,12}$/;
const NEW_PIN_PROMPT = "Állíts be egy PIN-kódot (4–12 számjegy).";

function showMaster(host: HTMLElement, mode: "setup" | "unlock"): Promise<void> {
  return new Promise((resolve) => {
    const first = secretField(mode === "setup" ? "főjelszó" : "főjelszó");
    const second = secretField("megerősítés");
    const status = text("p", "", "auth-note");
    const submit = button(mode === "setup" ? "Mentés" : "Feloldás");

    const attempt = async () => {
      const master = first.value;
      if (mode === "setup") {
        if (master.length < MIN_MASTER) {
          status.textContent = `A főjelszó legalább ${MIN_MASTER} karakter legyen.`;
          return;
        }
        if (master !== second.value) {
          status.textContent = "A két főjelszó nem egyezik.";
          return;
        }
      }
      submit.disabled = true;
      try {
        if (mode === "setup") await api.secretsSetup(master);
        else await api.secretsUnlock(master);
        resolve();
      } catch (error) {
        status.textContent = String(error);
        submit.disabled = false;
        first.value = "";
        first.focus();
      }
    };

    submit.addEventListener("click", () => void attempt());
    first.addEventListener("keydown", (event) => {
      if (event.key === "Enter" && mode === "unlock") void attempt();
    });
    second.addEventListener("keydown", (event) => {
      if (event.key === "Enter") void attempt();
    });

    const intro =
      mode === "setup"
        ? "Első indítás: állíts be egy főjelszót. Ez titkosítja a Google-fiókodat ezen a gépen, és nincs elmentve."
        : "Add meg a főjelszót a fiók feloldásához.";
    const children = mode === "setup"
      ? [text("h1", "D"), text("p", intro, "auth-note"), first, second, submit, status]
      : [text("h1", "D"), text("p", intro, "auth-note"), first, submit, status];
    frame(host, children);
    first.focus();
  });
}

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
    input.maxLength = 12;

    const account = text("p", email ?? "", "auth-note");
    const prompt = text("p", exists ? "Add meg a PIN-kódodat." : NEW_PIN_PROMPT, "auth-note");
    const status = text("p", "", "auth-note");
    const submit = button(exists ? "Feloldás" : "Tovább");
    let firstEntry: string | null = null;

    const attempt = async () => {
      const pin = input.value;
      if (!PIN_FORMAT.test(pin)) {
        status.textContent = "A PIN 4–12 számjegy legyen.";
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

    frame(host, [avatar, text("h1", "D"), account, prompt, input, submit, status]);
    input.focus();
  });
}

export async function ensureSignedIn(host: HTMLElement): Promise<void> {
  const secrets = await api.secretsStatus();
  await showMaster(host, secrets.hasStore ? "unlock" : "setup");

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
  retry.addEventListener("click", () => location.reload());
  const reset = button("Kijelentkezés");
  reset.addEventListener("click", async () => {
    await api.authLogout().catch(() => undefined);
    location.reload();
  });
  frame(host, [text("h1", "D"), text("p", message, "auth-note"), retry, reset]);
}
