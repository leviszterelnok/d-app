import { Range, StateEffect } from "@codemirror/state";
import { Decoration, DecorationSet, EditorView, ViewPlugin, ViewUpdate } from "@codemirror/view";
import { getCM } from "@replit/codemirror-vim";
import { api } from "../../core/api";

export const CATEGORIES_PATH = "cats";

export interface DefinitionRecord {
  journalPath: string;
  from: number;
  to: number;
}

export interface Definition {
  path: string;
  name: string;
  record: DefinitionRecord;
}

const addDefinitionEffect = StateEffect.define<Definition>();
const renamePrefixEffect = StateEffect.define<{ from: string; to: string }>();
const removeDefinitionEffect = StateEffect.define<string>();
const resizeDefinitionEffect = StateEffect.define<{ path: string; from: number; to: number }>();

function isDefinitionRecord(value: unknown): value is DefinitionRecord {
  if (typeof value !== "object" || value === null) return false;
  const record = value as Record<string, unknown>;
  return typeof record.journalPath === "string"
    && typeof record.from === "number"
    && Number.isInteger(record.from)
    && typeof record.to === "number"
    && Number.isInteger(record.to)
    && record.from >= 0
    && record.to >= record.from;
}

async function collectDefinitionFiles(dir: string, paths: string[]): Promise<void> {
  for (const entry of await api.vaultList(dir)) {
    const path = `${dir}/${entry.name}`;
    if (entry.folder) {
      await collectDefinitionFiles(path, paths);
    } else if (entry.name.endsWith(".json")) {
      paths.push(path);
    }
  }
}

export async function loadDefinitions(journalPath: string): Promise<Definition[]> {
  const paths: string[] = [];
  await collectDefinitionFiles(CATEGORIES_PATH, paths);
  const definitions: Definition[] = [];
  for (const path of paths) {
    const raw = await api.vaultRead(path);
    if (raw === null) continue;
    let parsed: unknown;
    try {
      parsed = JSON.parse(raw);
    } catch {
      throw new Error(`Hibás definíció-adat: ${path}`);
    }
    if (!isDefinitionRecord(parsed)) throw new Error(`Érvénytelen definíció-adat: ${path}`);
    if (parsed.journalPath !== journalPath) continue;
    const name = path.slice(CATEGORIES_PATH.length + 1, -".json".length);
    definitions.push({ path, name, record: parsed });
  }
  return definitions.sort((a, b) => a.name.localeCompare(b.name));
}

export async function readDefinition(path: string): Promise<DefinitionRecord> {
  const raw = await api.vaultRead(path);
  if (raw === null) throw new Error("A definíció nem található a Drive-on.");
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch (error) {
    throw new Error(`Hibás definíció-adat: ${path}`, { cause: error });
  }
  if (!isDefinitionRecord(parsed)) throw new Error(`Érvénytelen definíció-adat: ${path}`);
  return parsed;
}

export function definitionPath(name: string): string {
  return `${CATEGORIES_PATH}/${name}.json`;
}

export async function writeDefinition(name: string, record: DefinitionRecord): Promise<void> {
  const path = definitionPath(name);
  if ((await api.vaultRead(path)) !== null) throw new Error(`Már létezik definíció ezen a néven: ${name}`);
  const categoryPath = path.slice(0, path.lastIndexOf("/"));
  await api.vaultMkdir(categoryPath);
  await api.vaultWrite(path, JSON.stringify(record));
}

function decorations(view: EditorView, definitions: Definition[]): DecorationSet {
  const decoratedRanges: Range<Decoration>[] = [];
  const definitionsInOrder = definitions
    .map((definition) => ({
      name: definition.name,
      from: Math.max(0, Math.min(view.state.doc.length, definition.record.from)),
      to: Math.max(0, Math.min(view.state.doc.length, definition.record.to)),
    }))
    .sort((a, b) => a.from - b.from || a.to - b.to);
  for (const range of definitionsInOrder) {
    if (range.to > range.from) {
      decoratedRanges.push(Decoration.mark({
        attributes: { class: "cm-definition-range", title: range.name },
      }).range(range.from, range.to));
    }
    const lineStart = view.state.doc.lineAt(range.from).from;
    decoratedRanges.push(Decoration.line({
      attributes: { class: "cm-definition-name", "data-definition-name": range.name },
    }).range(lineStart));
  }
  return Decoration.set(decoratedRanges, true);
}

export function definitionRanges(
  initial: Definition[],
  onChange: (definitions: Definition[]) => void,
) {
  return ViewPlugin.fromClass(
    class {
      definitions = initial;
      decorations: DecorationSet;
      readonly cm: ReturnType<typeof getCM>;
      readonly onModeChange: (event: { mode: string }) => void;

      constructor(readonly view: EditorView) {
        this.decorations = decorations(view, this.definitions);
        this.cm = getCM(view);
        this.onModeChange = (event) => {
          view.dom.dataset.vimMode = event.mode;
        };
        this.cm?.on("vim-mode-change", this.onModeChange);
      }

      update(update: ViewUpdate) {
        let changed = false;
        if (update.docChanged) {
          this.definitions = this.definitions.map((definition) => ({
            ...definition,
            record: {
              ...definition.record,
              from: update.changes.mapPos(definition.record.from, -1),
              // Keep the boundary closed at the original end. Inserting at EOF
              // must not silently absorb the new line into the definition.
              to: update.changes.mapPos(definition.record.to, -1),
            },
          }));
          changed = true;
        }
        for (const transaction of update.transactions) {
          for (const effect of transaction.effects) {
            if (effect.is(addDefinitionEffect)) {
              this.definitions = [...this.definitions, effect.value].sort((a, b) => a.record.from - b.record.from);
              changed = true;
            } else if (effect.is(renamePrefixEffect)) {
              this.definitions = this.definitions.map((definition) => definition.path.startsWith(effect.value.from)
                ? {
                    ...definition,
                    path: `${effect.value.to}${definition.path.slice(effect.value.from.length)}`,
                    name: `${effect.value.to.slice(CATEGORIES_PATH.length + 1)}${definition.path.slice(effect.value.from.length, -".json".length)}`,
                  }
                : definition);
              changed = true;
            } else if (effect.is(removeDefinitionEffect)) {
              this.definitions = this.definitions.filter((definition) => definition.path !== effect.value);
              changed = true;
            } else if (effect.is(resizeDefinitionEffect)) {
              this.definitions = this.definitions.map((definition) => definition.path === effect.value.path
                ? { ...definition, record: { ...definition.record, from: effect.value.from, to: effect.value.to } }
                : definition);
              changed = true;
            }
          }
        }
        if (changed) {
          this.decorations = decorations(update.view, this.definitions);
          onChange(this.definitions);
        }
      }

      destroy() {
        this.cm?.off("vim-mode-change", this.onModeChange);
      }
    },
    { decorations: (plugin) => plugin.decorations },
  );
}

export function registerDefinition(view: EditorView, definition: Definition): void {
  view.dispatch({ effects: addDefinitionEffect.of(definition) });
}

export function renameDefinitionPrefix(view: EditorView, from: string, to: string): void {
  view.dispatch({ effects: renamePrefixEffect.of({ from, to }) });
}

export function removeDefinition(view: EditorView, path: string): void {
  view.dispatch({ effects: removeDefinitionEffect.of(path) });
}

export function resizeDefinition(view: EditorView, path: string, from: number, to: number): void {
  view.dispatch({ effects: resizeDefinitionEffect.of({ path, from, to }) });
}

export async function persistDefinitions(definitions: Definition[]): Promise<void> {
  await Promise.all(definitions.map(({ path, record }) => api.vaultWrite(path, JSON.stringify(record))));
}
