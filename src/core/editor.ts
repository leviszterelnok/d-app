import { Compartment, EditorState, Extension } from "@codemirror/state";
import { EditorView } from "@codemirror/view";
import { getCM, vim } from "@replit/codemirror-vim";
import { basicSetup } from "codemirror";

export interface EditorHandle {
  readonly view: EditorView;
  text(): string;
  setEditable(on: boolean): void;
  destroy(): void;
}

/**
 * CodeMirror + Vim. A Vim a basicSetup ELÉ kerül, különben a billentyűk nem a vimhez futnak.
 * Alapból csak olvasható; `setEditable(true)` engedi a szerkesztést.
 */
export function createEditor(
  parent: HTMLElement,
  doc: string,
  onChange: () => void,
  extra: Extension[] = [],
  startEditable = false,
): EditorHandle {
  const editable = new Compartment();
  const view = new EditorView({
    parent,
    state: EditorState.create({
      doc,
      extensions: [
        vim({ status: true }),
        basicSetup,
        editable.of(EditorState.readOnly.of(!startEditable)),
        EditorView.updateListener.of((update) => {
          if (update.docChanged) onChange();
        }),
        ...extra,
      ],
    }),
  });
  const cm = getCM(view);
  const onModeChange = (event: { mode: string }) => {
    view.dom.dataset.vimMode = event.mode;
  };
  cm?.on("vim-mode-change", onModeChange);
  view.dom.dataset.vimMode = cm?.state.vim?.mode ?? "normal";
  return {
    view,
    text: () => view.state.doc.toString(),
    setEditable: (on) => {
      view.dispatch({ effects: editable.reconfigure(EditorState.readOnly.of(!on)) });
    },
    destroy: () => {
      cm?.off("vim-mode-change", onModeChange);
      view.destroy();
    },
  };
}
