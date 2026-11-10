import {
  loadTodos,
  flushPendingTodos,
  mutateTodos,
  TodoItem,
  TodoPriority,
  TodoStatus,
} from "../../core/tasks";
import { TASK_CREATE_OPEN_EVENT } from "../../core/events";
import { registerView } from "../../core/registry";

const PRIORITIES: TodoPriority[] = ["urgent", "high", "normal", "low"];
const STATUS_LABELS: Record<TodoStatus, string> = {
  active: "Folyamatban",
  interrupted: "Megszakítva",
  done: "Kész",
};
const PRIORITY_LABELS: Record<TodoPriority, string> = {
  urgent: "Sürgős",
  high: "Magas",
  normal: "Normál",
  low: "Alacsony",
};

function el<K extends keyof HTMLElementTagNameMap>(tag: K, className?: string): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  return node;
}

function dateLabel(value: number): string {
  return new Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeStyle: "short" }).format(value);
}

function dateInputValue(value: number | null): string {
  if (value === null) return "";
  const date = new Date(value);
  const pad = (part: number) => String(part).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

function mountTasks(host: HTMLElement): () => void {
  const page = el("div", "todo");
  const header = el("header", "todo-header");
  const title = el("h1");
  title.textContent = "Feladatok";
  const addButton = el("button", "todo-add");
  addButton.type = "button";
  addButton.textContent = "+ Új feladat";
  header.append(title, addButton);

  const progress = el("div", "loading-track");
  progress.setAttribute("role", "progressbar");
  progress.setAttribute("aria-label", "Feladatok betöltése");
  progress.hidden = true;
  progress.append(el("span"));

  const layout = el("div", "todo-layout");
  const categoriesPanel = el("aside", "todo-categories");
  const categoryHeading = el("h2");
  categoryHeading.textContent = "Kategóriák";
  const categoryList = el("nav", "todo-category-list");
  categoryList.setAttribute("aria-label", "Feladat kategóriái");
  categoriesPanel.append(categoryHeading, categoryList);

  const center = el("section", "todo-main");
  const listHeading = el("h2", "todo-list-heading");
  const todoList = el("div", "todo-list");
  todoList.setAttribute("aria-label", "Feladatok");
  center.append(listHeading, todoList);

  const filters = el("aside", "todo-filters");
  filters.setAttribute("aria-label", "Feladat szűrők");
  const statusHeading = el("h2");
  statusHeading.textContent = "Állapot";
  const statusList = el("div", "todo-filter-list");
  const priorityHeading = el("h2");
  priorityHeading.textContent = "Prioritás";
  const priorityList = el("div", "todo-filter-list");
  const sortButton = el("button", "todo-filter");
  sortButton.type = "button";
  sortButton.textContent = "Rendezés: prioritás";
  filters.append(statusHeading, statusList, priorityHeading, priorityList, sortButton);
  layout.append(categoriesPanel, center, filters);

  const status = el("p", "todo-status");
  const undoDelete = el("button", "todo-icon-button");
  undoDelete.type = "button";
  undoDelete.textContent = "Visszavonás";
  undoDelete.hidden = true;
  undoDelete.setAttribute("aria-label", "Feladat törlésének visszavonása");
  const composer = el("dialog", "todo-dialog");
  const form = el("form", "todo-composer");
  form.method = "dialog";
  const composerTitle = el("h2");
  const taskInput = el("input");
  taskInput.name = "text";
  taskInput.required = true;
  taskInput.maxLength = 500;
  taskInput.placeholder = "Mit kell elintézni?";
  taskInput.setAttribute("aria-label", "Feladat");
  const categoryInput = el("input");
  categoryInput.name = "category";
  categoryInput.placeholder = "Kategória";
  categoryInput.setAttribute("aria-label", "Kategória");
  const prioritySelect = el("select");
  prioritySelect.name = "priority";
  prioritySelect.setAttribute("aria-label", "Prioritás");
  for (const priority of PRIORITIES) {
    const option = el("option");
    option.value = priority;
    option.textContent = PRIORITY_LABELS[priority];
    prioritySelect.append(option);
  }
  const dueInput = el("input");
  dueInput.type = "date";
  dueInput.name = "dueAt";
  dueInput.setAttribute("aria-label", "Határidő");
  const actions = el("div", "todo-composer-actions");
  const cancel = el("button");
  cancel.type = "button";
  cancel.textContent = "Mégse";
  const save = el("button", "todo-add");
  save.type = "submit";
  save.textContent = "Mentés";
  actions.append(cancel, save);
  form.append(composerTitle, taskInput, categoryInput, prioritySelect, dueInput, actions);
  composer.append(form);
  page.append(header, progress, layout, status, undoDelete, composer);
  host.append(page);

  let disposed = false;
  let request = 0;
  let pending = 0;
  let todos: TodoItem[] = [];
  let selectedCategory = "";
  let selectedStatus: TodoStatus | "all" = "active";
  let selectedPriority: TodoPriority | "all" = "all";
  let sortByPriority = true;
  let editingId: string | null = null;
  let recentlyDeleted: TodoItem | null = null;
  let undoTimer: number | null = null;
  let visibleRows: HTMLElement[] = [];

  const updateLoading = () => {
    progress.hidden = pending === 0;
    layout.toggleAttribute("aria-busy", pending > 0);
  };
  const beginLoading = () => {
    pending++;
    updateLoading();
    return () => {
      pending = Math.max(0, pending - 1);
      updateLoading();
    };
  };
  const report = (error: unknown) => {
    status.textContent = String(error);
  };

  function button(label: string, selected: boolean, activate: () => void): HTMLButtonElement {
    const item = el("button", "todo-filter");
    item.type = "button";
    item.textContent = label;
    item.setAttribute("aria-pressed", String(selected));
    item.addEventListener("click", activate);
    return item;
  }

  function focusRow(id: string | undefined): void {
    if (!id) return;
    visibleRows.find((row) => row.dataset.todoId === id)?.focus();
  }

  function renderCategories(): void {
    const categories = [...new Set(todos.map((item) => item.category).filter(Boolean))]
      .sort((a, b) => a.localeCompare(b));
    categoryList.replaceChildren();
    categoryList.append(button("Összes kategória", selectedCategory === "", () => {
      selectedCategory = "";
      render();
    }));
    for (const category of categories) {
      const count = todos.filter((item) => item.category === category).length;
      categoryList.append(button(`${category} · ${count}`, selectedCategory === category, () => {
        selectedCategory = category;
        render();
      }));
    }
  }

  function visibleTodos(): TodoItem[] {
    const priorityRank = (priority: TodoPriority) => PRIORITIES.indexOf(priority);
    return todos
      .filter((item) => !selectedCategory || item.category === selectedCategory)
      .filter((item) => selectedStatus === "all" || item.status === selectedStatus)
      .filter((item) => selectedPriority === "all" || item.priority === selectedPriority)
      .sort((a, b) => {
        if (sortByPriority) {
          const priority = priorityRank(a.priority) - priorityRank(b.priority);
          if (priority !== 0) return priority;
        }
        return (a.dueAt ?? Number.MAX_SAFE_INTEGER) - (b.dueAt ?? Number.MAX_SAFE_INTEGER)
          || b.createdAt - a.createdAt;
      });
  }

  async function updateTodo(id: string, update: Partial<TodoItem>): Promise<void> {
    const change = (items: TodoItem[]) => items.map((item) => item.id === id ? { ...item, ...update } : item);
    todos = change(todos);
    render();
    const finish = beginLoading();
    try {
      await mutateTodos(change);
    } catch (error) {
      report(error);
      void refresh();
    } finally {
      finish();
    }
  }

  function openComposer(initialText = "", item?: TodoItem): void {
    editingId = item?.id ?? null;
    composerTitle.textContent = item ? "Feladat szerkesztése" : "Új feladat";
    taskInput.value = item?.text ?? initialText;
    categoryInput.value = item?.category ?? selectedCategory;
    prioritySelect.value = item?.priority ?? "normal";
    dueInput.value = dateInputValue(item?.dueAt ?? null);
    composer.showModal();
    taskInput.focus();
    taskInput.select();
  }

  function deleteTodo(item: TodoItem): void {
    recentlyDeleted = item;
    undoDelete.hidden = false;
    undoDelete.textContent = `„${item.text.slice(0, 32)}” visszaállítása`;
    if (undoTimer !== null) window.clearTimeout(undoTimer);
    undoTimer = window.setTimeout(() => {
      recentlyDeleted = null;
      undoDelete.hidden = true;
      undoTimer = null;
    }, 8000);
    todos = todos.filter((value) => value.id !== item.id);
    render();
    const finish = beginLoading();
    mutateTodos((items) => items.filter((value) => value.id !== item.id))
      .catch((error) => { report(error); void refresh(); })
      .finally(finish);
  }

  undoDelete.addEventListener("click", () => {
    const item = recentlyDeleted;
    if (!item) return;
    recentlyDeleted = null;
    undoDelete.hidden = true;
    if (undoTimer !== null) window.clearTimeout(undoTimer);
    undoTimer = null;
    todos = [...todos, item];
    render();
    const finish = beginLoading();
    mutateTodos((items) => items.some((value) => value.id === item.id) ? items : [...items, item])
      .catch((error) => { report(error); void refresh(); })
      .finally(finish);
  });

  function render(): void {
    renderCategories();
    statusList.replaceChildren(
      button("Összes", selectedStatus === "all", () => { selectedStatus = "all"; render(); }),
      ...(["active", "interrupted", "done"] as const).map((value) =>
        button(STATUS_LABELS[value], selectedStatus === value, () => { selectedStatus = value; render(); })),
    );
    priorityList.replaceChildren(
      button("Mind", selectedPriority === "all", () => { selectedPriority = "all"; render(); }),
      ...PRIORITIES.map((value) =>
        button(PRIORITY_LABELS[value], selectedPriority === value, () => { selectedPriority = value; render(); })),
    );
    sortButton.textContent = `Rendezés: ${sortByPriority ? "prioritás" : "határidő"}`;
    listHeading.textContent = selectedCategory || "Minden feladat";
    todoList.replaceChildren();
    visibleRows = [];
    for (const item of visibleTodos()) {
      const row = el("article", `todo-row priority-${item.priority} status-${item.status}`);
      row.tabIndex = 0;
      row.dataset.todoId = item.id;
      row.setAttribute("aria-label", `${item.text}, ${STATUS_LABELS[item.status]}, ${PRIORITY_LABELS[item.priority]}`);
      const task = el("div", "todo-row-main");
      const label = el("strong", "todo-text");
      label.textContent = item.text;
      const metadata = el("div", "todo-meta");
      metadata.textContent = `Létrehozva ${dateLabel(item.createdAt)}${item.dueAt ? ` · Határidő ${dateLabel(item.dueAt)}` : ""}`;
      task.append(label, metadata);
      const priority = el("button", "todo-priority");
      priority.type = "button";
      priority.textContent = PRIORITY_LABELS[item.priority];
      priority.title = "Prioritás módosítása";
      priority.addEventListener("click", () => {
        const next = PRIORITIES[(PRIORITIES.indexOf(item.priority) + 1) % PRIORITIES.length];
        void updateTodo(item.id, { priority: next });
      });
      const state = el("select", "todo-state");
      state.setAttribute("aria-label", `Állapot: ${item.text}`);
      for (const value of ["active", "interrupted", "done"] as const) {
        const option = el("option");
        option.value = value;
        option.textContent = STATUS_LABELS[value];
        state.append(option);
      }
      state.value = item.status;
      state.addEventListener("change", () => void updateTodo(item.id, { status: state.value as TodoStatus }));
      const edit = el("button", "todo-icon-button");
      edit.type = "button";
      edit.textContent = "Szerkesztés";
      edit.setAttribute("aria-label", `Feladat szerkesztése: ${item.text}`);
      edit.addEventListener("click", () => openComposer("", item));
      const remove = el("button", "todo-icon-button");
      remove.type = "button";
      remove.textContent = "Törlés";
      remove.setAttribute("aria-label", `Feladat törlése: ${item.text}`);
      remove.addEventListener("click", () => deleteTodo(item));
      row.append(task, priority, state, edit, remove);
      row.addEventListener("keydown", (event) => {
        if (event.target !== row) return;
        const index = visibleRows.indexOf(row);
        if (event.key === "ArrowDown" || event.key === "j") {
          event.preventDefault();
          visibleRows[Math.min(index + 1, visibleRows.length - 1)]?.focus();
        } else if (event.key === "ArrowUp" || event.key === "k") {
          event.preventDefault();
          visibleRows[Math.max(index - 1, 0)]?.focus();
        } else if (event.key === "s") {
          event.preventDefault();
          const next = (["active", "interrupted", "done"] as TodoStatus[])[
            ((["active", "interrupted", "done"] as TodoStatus[]).indexOf(item.status) + 1) % 3
          ];
          void updateTodo(item.id, { status: next });
        } else if (event.key === "p") {
          event.preventDefault();
          const next = PRIORITIES[(PRIORITIES.indexOf(item.priority) + 1) % PRIORITIES.length];
          void updateTodo(item.id, { priority: next });
        } else if (event.key === "Enter" || event.key === "e") {
          event.preventDefault();
          openComposer("", item);
        } else if (event.key === " ") {
          event.preventDefault();
          void updateTodo(item.id, { status: item.status === "done" ? "active" : "done" });
        } else if (event.key === "Delete") {
          event.preventDefault();
          deleteTodo(item);
        }
      });
      visibleRows.push(row);
      todoList.append(row);
    }
    if (visibleRows.length === 0) {
      const empty = el("p", "todo-empty");
      empty.textContent = todos.length ? "Nincs a szűrésnek megfelelő feladat." : "Még nincs feladat.";
      todoList.append(empty);
    }
  }

  async function refresh(preserveCurrent = false): Promise<void> {
    const current = ++request;
    const focusedId = document.activeElement instanceof HTMLElement
      ? document.activeElement.closest<HTMLElement>(".todo-row")?.dataset.todoId
      : undefined;
    if (!preserveCurrent) {
      todoList.replaceChildren();
      categoryList.replaceChildren();
    }
    const finish = beginLoading();
    try {
      const loaded = await loadTodos();
      if (disposed || current !== request) return;
      todos = loaded;
      render();
      focusRow(focusedId);
      status.textContent = "";
    } catch (error) {
      if (current === request) report(error);
    } finally {
      finish();
    }
  }

  form.addEventListener("submit", (event) => {
    event.preventDefault();
    const text = taskInput.value.trim();
    if (!text) {
      taskInput.focus();
      return;
    }
    const category = categoryInput.value.trim() || "általános";
    const priority = prioritySelect.value as TodoPriority;
    const dueAt = dueInput.value ? new Date(`${dueInput.value}T23:59:59`).getTime() : null;
    const editing = editingId;
    composer.close();
    taskInput.value = "";
    let created: TodoItem | null = null;
    if (editing) {
      todos = todos.map((item) => item.id === editing ? { ...item, text, category, priority, dueAt } : item);
    } else {
      created = {
        id: crypto.randomUUID(),
        text,
        category,
        status: "active",
        priority,
        createdAt: Date.now(),
        dueAt,
      };
      todos = [...todos, created];
    }
    render();
    const finish = beginLoading();
    const job = editing
      ? mutateTodos((items) => items.map((item) => item.id === editing
        ? { ...item, text, category, priority, dueAt }
        : item))
      : mutateTodos((items) => created && !items.some((item) => item.id === created.id)
        ? [...items, created]
        : items);
    job.catch((error) => { report(error); void refresh(); }).finally(finish);
  });
  cancel.addEventListener("click", () => composer.close());
  addButton.addEventListener("click", () => openComposer());
  sortButton.addEventListener("click", () => {
    sortByPriority = !sortByPriority;
    render();
  });

  const onTaskCreate = (event: Event) => openComposer((event as CustomEvent<string>).detail ?? "");
  const onChanged = () => void refresh(true);
  const onKey = (event: KeyboardEvent) => {
    if (event.altKey || event.ctrlKey || event.metaKey) return;
    if (event.target instanceof HTMLElement) {
      const current = event.target.closest<HTMLButtonElement>(".todo-categories button, .todo-filters button");
      const direction = ({ ArrowUp: "k", ArrowDown: "j", ArrowLeft: "h", ArrowRight: "l" } as Record<string, string>)[event.key]
        ?? event.key.toLowerCase();
      if (current && ["h", "j", "k", "l"].includes(direction)) {
        const rect = current.getBoundingClientRect();
        const buttons = [...layout.querySelectorAll<HTMLButtonElement>(".todo-categories button:not(:disabled), .todo-filters button:not(:disabled)")]
          .filter((button) => !button.hidden && button.offsetWidth > 0 && button.offsetHeight > 0 && button !== current);
        const ranked = buttons.map((button) => {
          const next = button.getBoundingClientRect();
          const dx = next.left + next.width / 2 - (rect.left + rect.width / 2);
          const dy = next.top + next.height / 2 - (rect.top + rect.height / 2);
          const primary = direction === "h" ? -dx : direction === "l" ? dx : direction === "j" ? dy : -dy;
          const secondary = direction === "h" || direction === "l" ? Math.abs(dy) : Math.abs(dx);
          return { button, primary, score: Math.abs(primary) + secondary * 2 };
        }).filter((item) => item.primary > 0).sort((a, b) => a.score - b.score);
        if (ranked[0]) {
          event.preventDefault();
          ranked[0].button.focus();
          return;
        }
      }
    }
    if (event.target instanceof HTMLInputElement
      || event.target instanceof HTMLTextAreaElement || event.target instanceof HTMLSelectElement) return;
    if (event.key.toLowerCase() === "n") {
      event.preventDefault();
      openComposer();
    }
    if (event.key === "/") {
      event.preventDefault();
      categoryList.querySelector<HTMLButtonElement>(".todo-filter")?.focus();
    }
  };
  window.addEventListener(TASK_CREATE_OPEN_EVENT, onTaskCreate);
  window.addEventListener("d:tasks-changed", onChanged);
  page.addEventListener("keydown", onKey);
  void flushPendingTodos().catch(report);
  void refresh();

  return () => {
    disposed = true;
    window.removeEventListener(TASK_CREATE_OPEN_EVENT, onTaskCreate);
    window.removeEventListener("d:tasks-changed", onChanged);
    page.removeEventListener("keydown", onKey);
    if (undoTimer !== null) window.clearTimeout(undoTimer);
    if (composer.open) composer.close();
  };
}

registerView({
  id: "tasks",
  title: "Feladatok",
  mount(host) {
    return mountTasks(host);
  },
});
