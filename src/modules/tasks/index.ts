import {
  latestQTasks,
  loadQTasks,
  loadTodos,
  mutateQTasks,
  mutateTodos,
  QTask,
  TASKS_CHANGED,
  TodoItem,
} from "../../core/tasks";
import { registerView } from "../../core/registry";

/**
 * TODO (kategóriás teendők) és QTASK (egy szavas, nagybetűs gondolatok, a legfrissebb 10).
 * Az adatok a tasks rétegben vannak; ez a nézet csak megjelenít és műveleteket indít.
 */

const DEFAULT_CATEGORY = "általános";

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function uid(): string {
  return `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 7)}`;
}

function mountTasks(host: HTMLElement): () => void {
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

  let disposed = false;
  const report = (error: unknown) => {
    status.textContent = String(error);
  };

  function todoRow(item: TodoItem): HTMLElement {
    const row = el("div", "todo-row");
    const check = el("input");
    check.type = "checkbox";
    check.checked = item.done;
    check.addEventListener("change", () => {
      mutateTodos((items) => items.map((i) => (i.id === item.id ? { ...i, done: check.checked } : i))).catch(report);
    });
    const label = el("span", "todo-text");
    label.textContent = item.text;
    if (item.done) label.classList.add("done");
    const del = el("button", "tree-del");
    del.textContent = "×";
    del.addEventListener("click", () => {
      mutateTodos((items) => items.filter((i) => i.id !== item.id)).catch(report);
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
      mutateQTasks((items) => items.filter((x) => x.id !== q.id)).catch(report);
    });
    row.append(label, del);
    return row;
  }

  function renderTodos(items: TodoItem[]): void {
    todoList.replaceChildren();
    const groups = new Map<string, TodoItem[]>();
    for (const item of items) {
      const key = item.category || DEFAULT_CATEGORY;
      groups.set(key, [...(groups.get(key) ?? []), item]);
    }
    for (const [category, group] of groups) {
      const heading = el("div", "todo-cat");
      heading.textContent = category.toUpperCase();
      todoList.append(heading, ...group.map(todoRow));
    }
  }

  function renderQTasks(items: QTask[]): void {
    qList.replaceChildren(...latestQTasks(items).map(qRow));
  }

  async function refresh(): Promise<void> {
    try {
      const [todos, qtasks] = await Promise.all([loadTodos(), loadQTasks()]);
      if (disposed) return;
      renderTodos(todos);
      renderQTasks(qtasks);
      status.textContent = "";
    } catch (error) {
      report(error);
    }
  }

  form.addEventListener("submit", (event) => {
    event.preventDefault();
    const text = textInput.value.trim();
    if (!text) return;
    const category = catInput.value.trim().toLowerCase();
    textInput.value = "";
    textInput.focus();
    mutateTodos((items) => [
      ...items,
      { id: uid(), text, category, done: false, createdAt: Date.now() },
    ]).catch(report);
  });

  qInput.addEventListener("keydown", (event) => {
    if (event.key !== "Enter") return;
    const word = qInput.value.trim().split(/\s+/)[0]?.toUpperCase() ?? "";
    if (!word) return;
    qInput.value = "";
    mutateQTasks((items) => [...items, { id: uid(), text: word, createdAt: Date.now() }]).catch(report);
  });

  const onChanged = () => void refresh();
  window.addEventListener(TASKS_CHANGED, onChanged);
  void refresh();

  return () => {
    disposed = true;
    window.removeEventListener(TASKS_CHANGED, onChanged);
  };
}

registerView({
  id: "tasks",
  title: "TODO",
  mount(host) {
    return mountTasks(host);
  },
});
