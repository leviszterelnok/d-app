import "./styles.css";
import { mountApp } from "./app/app";

const host = document.getElementById("app");
if (!host) {
  throw new Error("Hiányzik a #app elem");
}
mountApp(host);
