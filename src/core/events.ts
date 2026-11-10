/** Az app-szintű eseménynevek egy helyen (nincs körkörös import a belépési pont felé). */

/** Zárolás: a PIN-kapu újra lefut, a nézetek leállnak. */
export const LOCK_EVENT = "d:lock";

export function requestLock(): void {
  window.dispatchEvent(new Event(LOCK_EVENT));
}
