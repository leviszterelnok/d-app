import { api, setPendingUpload } from "./api";

/**
 * TODO és QTASK tárolása. Minden írás sorosan fut (egymás után), és friss olvasásra épül,
 * így a TODO nézet, a feladat/QTASK parancsok és a szekció-alapú törlés nem írják felül egymást.
 */

export interface TodoItem {
  id: string;
  text: string;
  category: string;
  status: TodoStatus;
  priority: TodoPriority;
  createdAt: number;
  dueAt: number | null;
}

export type TodoStatus = "active" | "interrupted" | "done";
export type TodoPriority = "low" | "normal" | "high" | "urgent";

export interface NewTodo {
  category?: string;
  priority?: TodoPriority;
  dueAt?: number | null;
}

export interface QTask {
  id: string;
  text: string;
  createdAt: number;
}

export const TASKS_CHANGED = "d:tasks-changed";
export const QTASK_SHOWN = 10;
const TODO_PATH = "todo.json";
const QTASK_PATH = "qtasks.json";
const pendingTodoChanges: Array<(items: TodoItem[]) => TodoItem[]> = [];

let queue: Promise<unknown> = Promise.resolve();

function serial<T>(job: () => Promise<T>): Promise<T> {
  const run = queue.then(job, job);
  queue = run.catch(() => undefined);
  return run;
}

function uid(): string {
  return `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 7)}`;
}

async function readItems<T>(path: string): Promise<T[]> {
  const raw = await api.vaultRead(path);
  if (!raw) return [];
  const parsed = JSON.parse(raw) as { items?: unknown };
  return Array.isArray(parsed.items) ? parsed.items as T[] : [];
}

function normalizeTodo(value: unknown): TodoItem {
  if (typeof value !== "object" || value === null) throw new Error("Hibás feladatadat.");
  const item = value as Record<string, unknown>;
  if (typeof item.id !== "string" || typeof item.text !== "string" || !item.text.trim()) {
    throw new Error("Hibás feladatadat: hiányzó azonosító vagy szöveg.");
  }
  const status: TodoStatus = item.status === "active" || item.status === "interrupted" || item.status === "done"
    ? item.status
    : item.done === true ? "done" : "active";
  const priority: TodoPriority = item.priority === "low" || item.priority === "normal"
    || item.priority === "high" || item.priority === "urgent" ? item.priority : "normal";
  const createdAt = typeof item.createdAt === "number" && Number.isFinite(item.createdAt)
    ? item.createdAt
    : Date.now();
  return {
    id: item.id,
    text: item.text.trim(),
    category: typeof item.category === "string" && item.category.trim() ? item.category.trim() : "általános",
    status,
    priority,
    createdAt,
    dueAt: typeof item.dueAt === "number" && Number.isFinite(item.dueAt) ? item.dueAt : null,
  };
}

async function writeItems<T>(path: string, items: T[]): Promise<void> {
  await api.vaultWrite(path, JSON.stringify({ items }, null, 2));
}

function notify(): void {
  window.dispatchEvent(new Event(TASKS_CHANGED));
}

function applyPendingTodoChanges(items: TodoItem[]): TodoItem[] {
  return pendingTodoChanges.reduce((current, change) => change(current), items);
}

export function loadTodos(): Promise<TodoItem[]> {
  return serial(async () => applyPendingTodoChanges((await readItems<unknown>(TODO_PATH)).map(normalizeTodo)));
}

export function loadQTasks(): Promise<QTask[]> {
  return serial(() => readItems<QTask>(QTASK_PATH));
}

/** A legfrissebb QTASK-ok, újtól a régebbi felé. */
export function latestQTasks(items: QTask[]): QTask[] {
  return [...items].sort((a, b) => b.createdAt - a.createdAt).slice(0, QTASK_SHOWN);
}

export function mutateTodos(change: (items: TodoItem[]) => TodoItem[]): Promise<void> {
  return serial(async () => {
    try {
      const current = applyPendingTodoChanges((await readItems<unknown>(TODO_PATH)).map(normalizeTodo));
      await writeItems(TODO_PATH, change(current));
      pendingTodoChanges.length = 0;
      setPendingUpload(TODO_PATH, false);
      notify();
    } catch (error) {
      pendingTodoChanges.push(change);
      setPendingUpload(TODO_PATH, true);
      notify();
      throw error;
    }
  });
}

export function flushPendingTodos(): Promise<void> {
  return serial(async () => {
    if (pendingTodoChanges.length === 0) return;
    const items = applyPendingTodoChanges((await readItems<unknown>(TODO_PATH)).map(normalizeTodo));
    await writeItems(TODO_PATH, items);
    pendingTodoChanges.length = 0;
    setPendingUpload(TODO_PATH, false);
    notify();
  });
}

export function mutateQTasks(change: (items: QTask[]) => QTask[]): Promise<void> {
  return serial(async () => {
    await writeItems(QTASK_PATH, change(await readItems<QTask>(QTASK_PATH)));
    notify();
  });
}

export function addTodo(text: string, options: NewTodo = {}): Promise<void> {
  const item: TodoItem = {
    id: uid(),
    text: text.trim(),
    category: options.category?.trim() || "általános",
    status: "active",
    priority: options.priority ?? "normal",
    createdAt: Date.now(),
    dueAt: options.dueAt ?? null,
  };
  return mutateTodos((items) => items.some((value) => value.id === item.id) ? items : [...items, item]);
}

export function addQTask(word: string): Promise<void> {
  const text = word.trim().split(/\s+/)[0]?.toUpperCase() ?? "";
  if (!text) return Promise.resolve();
  return mutateQTasks((items) => [...items, { id: uid(), text, createdAt: Date.now() }]);
}

/**
 * Szekció-alapú automatikus törlés: ha egy szekció címe megegyezik egy QTASK-kal,
 * a QTASK törlődik. Csak akkor ír, ha tényleg változott valami.
 */
export function removeQTasksNamed(titles: string[]): Promise<void> {
  const keys = new Set(titles.map((t) => t.trim().toUpperCase()).filter(Boolean));
  if (keys.size === 0) return Promise.resolve();
  return serial(async () => {
    const items = await readItems<QTask>(QTASK_PATH);
    const kept = items.filter((q) => !keys.has(q.text.toUpperCase()));
    if (kept.length === items.length) return;
    await writeItems(QTASK_PATH, kept);
    notify();
  });
}

/** Markdown szekciócímek (`#`-től `######`-ig) a szövegből. */
export function headingTitles(markdown: string): string[] {
  const titles: string[] = [];
  for (const line of markdown.split("\n")) {
    const match = /^#{1,6}\s+(.+?)\s*$/.exec(line);
    if (match) titles.push(match[1]);
  }
  return titles;
}

if (typeof window !== "undefined") {
  window.addEventListener("online", () => {
    void flushPendingTodos().catch((error) => console.error("feladatok feltöltése sikertelen", error));
  });
}
