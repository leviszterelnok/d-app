import { api } from "./api";

/**
 * TODO és QTASK tárolása. Minden írás sorosan fut (egymás után), és friss olvasásra épül,
 * így a TODO nézet, a dt/dq parancsok és a szekció-alapú törlés nem írják felül egymást.
 */

export interface TodoItem {
  id: string;
  text: string;
  category: string;
  done: boolean;
  createdAt: number;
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
  return Array.isArray(parsed.items) ? (parsed.items as T[]) : [];
}

async function writeItems<T>(path: string, items: T[]): Promise<void> {
  await api.vaultWrite(path, JSON.stringify({ items }, null, 2));
}

function notify(): void {
  window.dispatchEvent(new Event(TASKS_CHANGED));
}

export function loadTodos(): Promise<TodoItem[]> {
  return serial(() => readItems<TodoItem>(TODO_PATH));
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
    await writeItems(TODO_PATH, change(await readItems<TodoItem>(TODO_PATH)));
    notify();
  });
}

export function mutateQTasks(change: (items: QTask[]) => QTask[]): Promise<void> {
  return serial(async () => {
    await writeItems(QTASK_PATH, change(await readItems<QTask>(QTASK_PATH)));
    notify();
  });
}

export function addTodo(text: string, category = ""): Promise<void> {
  const item: TodoItem = {
    id: uid(),
    text,
    category: category.trim().toLowerCase(),
    done: false,
    createdAt: Date.now(),
  };
  return mutateTodos((items) => [...items, item]);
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
