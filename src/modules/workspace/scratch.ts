import { api } from "../../core/api";
import { EditorView } from "@codemirror/view";
import { createEditor } from "../../core/editor";

/**
 * Scratchpad: a napló mellett álló, mindig szerkeszthető jegyzetterület (`scratchpad.md`).
 * Asztalin vékony oszlop, mobilon a naplóval egymás mellett, vízszintesen görgethető.
 */

const PATH = "scratchpad.md";
const SAVE_DELAY_MS = 800;

export interface ScratchPanel {
  readonly el: HTMLElement;
  destroy(): void;
}

export async function mountScratch(): Promise<ScratchPanel> {
  const el = document.createElement("section");
  el.className = "scratch";

  const label = document.createElement("div");
  label.className = "scratch-label";
  label.textContent = "scratchpad";
  const body = document.createElement("div");
  body.className = "scratch-body";
  el.append(label, body);

  const initial = (await api.vaultRead(PATH)) ?? "";
  let timer: number | null = null;

  const save = async () => {
    timer = null;
    try {
      await api.vaultWrite(PATH, editor.text());
    } catch (error) {
      label.textContent = `mentési hiba: ${String(error)}`;
    }
  };

  const editor = createEditor(body, initial, () => {
    if (timer !== null) window.clearTimeout(timer);
    timer = window.setTimeout(() => void save(), SAVE_DELAY_MS);
  }, [EditorView.lineWrapping], true);

  return {
    el,
    destroy() {
      if (timer !== null) {
        window.clearTimeout(timer);
        void save();
      }
      editor.destroy();
    },
  };
}
