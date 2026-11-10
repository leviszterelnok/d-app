/** Az app-szintű eseménynevek egy helyen (nincs körkörös import a belépési pont felé). */

/** Zárolás: a PIN-kapu újra lefut, a nézetek leállnak. */
export const LOCK_EVENT = "d:lock";
export const NAVIGATE_EVENT = "d:navigate";
export const TASK_CREATE_EVENT = "d:task-create";
export const TASK_CREATE_OPEN_EVENT = "d:task-create-open";
export const JOURNAL_OPEN_EVENT = "d:journal-open";
export const WORKSPACE_HOME_EVENT = "d:workspace-home";

export function requestLock(): void {
  window.dispatchEvent(new Event(LOCK_EVENT));
}

export function navigateToView(id: string): void {
  window.dispatchEvent(new CustomEvent<string>(NAVIGATE_EVENT, { detail: id }));
}

export function requestTaskCreate(text = ""): void {
  window.dispatchEvent(new CustomEvent<string>(TASK_CREATE_EVENT, { detail: text }));
}
