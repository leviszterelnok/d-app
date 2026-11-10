import { RangeSetBuilder } from "@codemirror/state";
import { EditorView, ViewPlugin, ViewUpdate, Decoration, DecorationSet } from "@codemirror/view";

const MARKER = /^<!--d-scratch:([a-z0-9-]+):([^>]*)-->$/;

export function newScratchId(): string {
  return crypto.randomUUID();
}

export function scratchPath(id: string): string {
  return `scratchpad-${id}.md`;
}

export function scratchMarker(id: string, preview = ""): string {
  return `<!--d-scratch:${id}:${encodeURIComponent(preview)}-->`;
}

export function scratchMarkerData(line: string): { id: string; preview: string } | null {
  const match = MARKER.exec(line);
  if (!match) return null;
  try {
    return { id: match[1], preview: decodeURIComponent(match[2]) };
  } catch {
    return { id: match[1], preview: "" };
  }
}

function scratchDecorations(view: EditorView): DecorationSet {
  const builder = new RangeSetBuilder<Decoration>();
  for (let number = 1; number <= view.state.doc.lines; number++) {
    const line = view.state.doc.line(number);
    const marker = scratchMarkerData(line.text);
    if (!marker) continue;
    builder.add(
      line.from,
      line.from,
      Decoration.line({
        attributes: {
          class: "cm-scratch-line",
          "data-scratch-id": marker.id,
          "data-scratch-preview": marker.preview || "scratchpad",
        },
      }),
    );
  }
  return builder.finish();
}

export function scratchLines(onOpen: (id: string) => void) {
  return ViewPlugin.fromClass(
    class {
      decorations: DecorationSet;
      readonly onClick: (event: MouseEvent) => void;

      constructor(readonly view: EditorView) {
        this.decorations = scratchDecorations(view);
        this.onClick = (event) => {
          const target = event.target;
          if (!(target instanceof Element)) return;
          const line = target.closest<HTMLElement>(".cm-scratch-line");
          const id = line?.dataset.scratchId;
          if (id) onOpen(id);
        };
        view.dom.addEventListener("click", this.onClick);
      }

      update(update: ViewUpdate) {
        if (update.docChanged) this.decorations = scratchDecorations(update.view);
      }

      destroy() {
        this.view.dom.removeEventListener("click", this.onClick);
      }
    },
    { decorations: (plugin) => plugin.decorations },
  );
}

export function updateScratchPreview(view: EditorView, id: string, text: string): boolean {
  const preview = text.split(/\r?\n/, 1)[0] ?? "";
  for (let number = 1; number <= view.state.doc.lines; number++) {
    const line = view.state.doc.line(number);
    const marker = scratchMarkerData(line.text);
    if (marker?.id !== id) continue;
    const replacement = scratchMarker(id, preview);
    if (replacement === line.text) return false;
    view.dispatch({ changes: { from: line.from, to: line.to, insert: replacement } });
    return true;
  }
  return false;
}
