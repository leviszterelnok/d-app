import "./styles.css";
import { mountApp } from "./app/app";
import { initTheme } from "./core/themes";
import { ensureSignedIn, showFatal } from "./modules/auth";

initTheme();
const host = document.getElementById("app");
if (!host) {
  throw new Error("Hiányzik a #app elem");
}
ensureSignedIn(host)
  .then(() => mountApp(host))
  .catch((error) => showFatal(host, String(error)));
