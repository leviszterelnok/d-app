import { EditorState, Extension } from "@codemirror/state";
import { EditorView } from "@codemirror/view";
import { vim } from "@replit/codemirror-vim";
import { basicSetup } from "codemirror";
import { registerView } from "../../core/registry";

/**
 * Szövegszerkesztő nézet: CodeMirror 6 + Vim emuláció.
 * A Vim kiterjesztés a basicSetup ELÉ kerül, különben a billentyűk nem a vimhez futnak.
 */
export function createEditorExtensions(): Extension[] {
  return [vim(), basicSetup];
}

registerView({
  id: "editor",
  title: "Szerkesztő",
  mount(host) {
    const view = new EditorView({
      state: EditorState.create({
        doc: "# D\n\nIde jön a szöveg.\n",
        extensions: createEditorExtensions(),
      }),
      parent: host,
    });
    view.focus();
    return () => view.destroy();
  },
});
