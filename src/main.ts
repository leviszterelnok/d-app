import "./styles.css";
import { mountApp } from "./app/app";
import { initTheme } from "./core/themes";

initTheme();
const host = document.getElementById("app");
if (!host) {
  throw new Error("Hiányzik a #app elem");
}
mountApp(host);
