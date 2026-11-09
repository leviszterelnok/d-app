/**
 * Modul-regiszter: minden funkció (nézet, mód, blokk, parancs) ide regisztrálja magát.
 * Új funkció hozzáadásakor csak új modult kell írni és importálni a `modules/index.ts`-ben;
 * a meglévő modulokat nem kell módosítani.
 */

export interface ViewModule {
  /** Egyedi azonosító, pl. "editor", "todo" */
  readonly id: string;
  /** Megjelenő cím */
  readonly title: string;
  /** Felcsatolja a nézetet a megadott konténerbe. Visszaadhat takarító függvényt. */
  mount(host: HTMLElement): void | (() => void);
}

const views = new Map<string, ViewModule>();

export function registerView(view: ViewModule): void {
  if (views.has(view.id)) {
    throw new Error(`Már regisztrált nézet: ${view.id}`);
  }
  views.set(view.id, view);
}

export function getViews(): readonly ViewModule[] {
  return [...views.values()];
}

export function getView(id: string): ViewModule | undefined {
  return views.get(id);
}
