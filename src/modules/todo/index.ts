import { api } from "../../core/api";
import { registerView } from "../../core/registry";

/**
 * TODO: kategóriás feladatok, és QTASK: egy szavas, nagybetűs gondolatok, a legfrissebb 10 látszik.
 * Mindkettő JSON-ként a D mappában (`todo.json`, `qtasks.json`).
 */

const TODO_PATH = "todo.json";
const QTASK_PATH = "qtasks.json";
const QTASK_SHOWN = 10;
const SAVE_DELAY_MS = 500;
const DEFAULT_CATEGORY = "általános";

interface TodoItem {
  id: string;
  text: string;
  category: string;
  done: boolean;
  createdAt: number;
}

interface QTask {
  id: string;
  text: string;
  createdAt: number;
}

interface TodoFile {
  items: TodoItem[];
}

interface QTaskFile {
  items: QTask[];
}

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function uid(): string {
  return `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 7)}`;
}

async function loadJson<T>(path: string, fallback: T): Promise<T> {
  const raw = await api.vaultRead(path);
  return raw === null ? fallback : (JSON.parse(raw) as T);
}

function mountTodo(host: HTMLElement): () => void {
  let todo: TodoItem[] = [];
  let qtasks: QTask[] = [];
  let timer: number | null = null;

  const page = el("div", "todo");
  const todoHead = el("h2");
  todoHead.textContent = "Feladatok";
  const form = el("form", "todo-form");
  const textInput = el("input");
  textInput.placeholder = "feladat";
  const catInput = el("input");
  catInput.placeholder = "kategória";
  const addBtn = el("button", "auth-button");
  addBtn.type = "submit";
  addBtn.textContent = "+";
  form.append(textInput, catInput, addBtn);
  const todoList = el("div", "todo-list");

  const qHead = el("h2");
  qHead.textContent = "QTASK";
  const qInput = el("input");
  qInput.placeholder = "egy szó, Enter";
  const qList = el("div", "todo-list");
  const status = el("p", "auth-note");

  page.append(todoHead, form, todoList, qHead, qInput, qList, status);
  host.append(page);

  function changed(): void {
    status.textContent = "…";
    if (timer !== null) window.clearTimeout(timer);
    timer = window.setTimeout(() => void flush(), SAVE_DELAY_MS);
  }

  async function flush(): Promise<void> {
    timer = null;
    try {
      await api.vaultWrite(TODO_PATH, JSON.stringify({ items: todo }, null, 2));
      await api.vaultWrite(QTASK_PATH, JSON.stringify({ items: qtasks }, null, 2));
      status.textContent = "mentve";
    } catch (error) {
      status.textContent = String(error);
    }
  }

  function todoRow(item: TodoItem): HTMLElement {
    const row = el("div", "todo-row");
    const check = el("input");
    check.type = "checkbox";
    check.checked = item.done;
    check.addEventListener("change", () => {
      item.done = check.checked;
      changed();
      render();
    });
    const label = el("span", "todo-text");
    label.textContent = item.text;
    if (item.done) label.classList.add("done");
    const del = el("button", "tree-del");
    del.textContent = "×";
    del.addEventListener("click", () => {
      todo = todo.filter((i) => i.id !== item.id);
      changed();
      render();
    });
    row.append(check, label, del);
    return row;
  }

  function qRow(q: QTask): HTMLElement {
    const row = el("div", "todo-row");
    const label = el("span", "todo-text qtask");
    label.textContent = q.text;
    const del = el("button", "tree-del");
    del.textContent = "×";
    del.addEventListener("click", () => {
      qtasks = qtasks.filter((x) => x.id !== q.id);
      changed();
      render();
    });
    row.append(label, del);
    return row;
  }

  function render(): void {
    todoList.replaceChildren();
    const groups = new Map<string, TodoItem[]>();
    for (const item of todo) {
      const key = item.category || DEFAULT_CATEGORY;
      groups.set(key, [...(groups.get(key) ?? []), item]);
    }
    for (const [category, items] of groups) {
      const heading = el("div", "todo-cat");
      heading.textContent = category.toUpperCase();
      todoList.append(heading);
      for (const item of items) todoList.append(todoRow(item));
    }

    qList.replaceChildren();
    const latest = [...qtasks].sort((a, b) => b.createdAt - a.createdAt).slice(0, QTASK_SHOWN);
    for (const q of latest) qList.append(qRow(q));
  }

  form.addEventListener("submit", (event) => {
    event.preventDefault();
    const text = textInput.value.trim();
    if (!text) return;
    todo.push({
      id: uid(),
      text,
      category: catInput.value.trim().toLowerCase(),
      done: false,
      createdAt: Date.now(),
    });
    textInput.value = "";
    changed();
    render();
    textInput.focus();
  });

  qInput.addEventListener("keydown", (event) => {
    if (event.key !== "Enter") return;
    const word = qInput.value.trim().split(/\s+/)[0]?.toUpperCase() ?? "";
    if (!word) return;
    qtasks.push({ id: uid(), text: word, createdAt: Date.now() });
    qInput.value = "";
    changed();
    render();
  });

  void (async () => {
    try {
      todo = (await loadJson<TodoFile>(TODO_PATH, { items: [] })).items;
      qtasks = (await loadJson<QTaskFile>(QTASK_PATH, { items: [] })).items;
      render();
    } catch (error) {
      status.textContent = `betöltési hiba: ${String(error)}`;
    }
  })();

  return () => {
    if (timer !== null) {
      window.clearTimeout(timer);
      void flush();
    }
  };
}

registerView({
  id: "todo",
  title: "TODO",
  mount(host) {
    return mountTodo(host);
  },
});
