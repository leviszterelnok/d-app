import "./styles.css";
import { mountApp } from "./app/app";
import { initTheme } from "./core/themes";
import { ensureSignedIn, showFatal } from "./modules/auth";
import { LOCK_EVENT } from "./core/events";
import { API_LOADING_EVENT } from "./core/api";

initTheme();
const loading = document.createElement("div");
loading.className = "global-loading";
loading.setAttribute("role", "progressbar");
loading.setAttribute("aria-label", "Betöltés");
loading.hidden = true;
document.body.append(loading);
window.addEventListener(API_LOADING_EVENT, (event) => {
  loading.hidden = (event as CustomEvent<number>).detail === 0;
});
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
