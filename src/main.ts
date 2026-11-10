import "./styles.css";
import { mountApp } from "./app/app";
import { initTheme } from "./core/themes";
import { ensureSignedIn, showFatal } from "./modules/auth";
import { LOCK_EVENT } from "./core/events";

initTheme();
const host = document.getElementById("app");
if (!host) {
  throw new Error("Hiányzik a #app elem");
}

let teardown: (() => void) | null = null;

function boot(): void {
  teardown?.();
  teardown = null;
  ensureSignedIn(host!)
    .then(() => {
      teardown = mountApp(host!);
    })
    .catch((error) => showFatal(host!, String(error)));
}

window.addEventListener(LOCK_EVENT, boot);
boot();
