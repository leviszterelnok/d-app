/**
 * Témák. Egy téma = színek + tipográfia + élek. Új stílus hozzáadása:
 * egy új objektum a `THEMES` tömbbe; a beállítások nézet automatikusan listázza.
 */

export interface ThemeColors {
  readonly bg: string;
  readonly surface: string;
  readonly text: string;
  readonly muted: string;
  readonly accent: string;
  readonly border: string;
}

export interface Theme {
  readonly id: string;
  readonly name: string;
  readonly colors: ThemeColors;
  readonly font: string;
  readonly mono: string;
  readonly radius: string;
  readonly borderWidth: string;
}

const SYSTEM_FONT = 'system-ui, sans-serif';
const MONO = 'ui-monospace, Menlo, Consolas, monospace';

export const THEMES: readonly Theme[] = [
  {
    id: "alap-vilagos",
    name: "Alap · világos",
    colors: { bg: "#f4f4f5", surface: "#e6e6e8", text: "#1c1c1f", muted: "#6b6b73", accent: "#3b6ea8", border: "#c8c8cd" },
    font: SYSTEM_FONT,
    mono: MONO,
    radius: "6px",
    borderWidth: "1px",
  },
  {
    id: "alap-sotet",
    name: "Alap · sötét",
    colors: { bg: "#1b1b1e", surface: "#26262a", text: "#e6e6ea", muted: "#8a8a94", accent: "#6f9fd6", border: "#3a3a40" },
    font: SYSTEM_FONT,
    mono: MONO,
    radius: "6px",
    borderWidth: "1px",
  },
  {
    id: "grafit",
    name: "Grafit",
    colors: { bg: "#141416", surface: "#1f1f23", text: "#d8d8dc", muted: "#78787f", accent: "#8fb3d9", border: "#2e2e34" },
    font: SYSTEM_FONT,
    mono: MONO,
    radius: "4px",
    borderWidth: "1px",
  },
  {
    id: "ocean",
    name: "Óceán",
    colors: { bg: "#0c1a2b", surface: "#122a44", text: "#f2f7fc", muted: "#8fa9c4", accent: "#4ea8de", border: "#1d3d5e" },
    font: SYSTEM_FONT,
    mono: MONO,
    radius: "8px",
    borderWidth: "1px",
  },
  {
    id: "pixel",
    name: "Pixel",
    colors: { bg: "#1d1a2e", surface: "#2a2542", text: "#f4eee0", muted: "#8f87b8", accent: "#ffd23f", border: "#0c0a18" },
    font: '"Silkscreen", monospace',
    mono: '"VT323", monospace',
    radius: "0px",
    borderWidth: "3px",
  },
  {
    id: "freetime",
    name: "Freetime",
    colors: { bg: "#0d0d0d", surface: "#161616", text: "#c8c8c2", muted: "#5c5c52", accent: "#8fb596", border: "#242424" },
    font: SYSTEM_FONT,
    mono: '"JetBrains Mono", ui-monospace, Menlo, Consolas, monospace',
    radius: "4px",
    borderWidth: "1px",
  },
];

const STORAGE_KEY = "d.theme";
const DEFAULT_LIGHT = "alap-vilagos";
const DEFAULT_DARK = "alap-sotet";

export function getThemes(): readonly Theme[] {
  return THEMES;
}

function defaultThemeId(): string {
  return window.matchMedia?.("(prefers-color-scheme: dark)").matches ? DEFAULT_DARK : DEFAULT_LIGHT;
}

function findTheme(id: string | null): Theme | undefined {
  return THEMES.find((t) => t.id === id);
}

export function getActiveThemeId(): string {
  return document.documentElement.dataset.theme ?? defaultThemeId();
}

/** Felviszi a témát a CSS-változókba és elmenti. Ismeretlen id esetén az alapértelmezett lesz. */
export function applyTheme(id: string): void {
  const theme = findTheme(id) ?? findTheme(defaultThemeId())!;
  const style = document.documentElement.style;
  const { colors } = theme;
  style.setProperty("--bg", colors.bg);
  style.setProperty("--surface", colors.surface);
  style.setProperty("--text", colors.text);
  style.setProperty("--muted", colors.muted);
  style.setProperty("--accent", colors.accent);
  style.setProperty("--border", colors.border);
  style.setProperty("--border-w", theme.borderWidth);
  style.setProperty("--radius", theme.radius);
  style.setProperty("--font", theme.font);
  style.setProperty("--mono", theme.mono);
  document.documentElement.dataset.theme = theme.id;
  try {
    localStorage.setItem(STORAGE_KEY, theme.id);
  } catch {
    // Nem kritikus: a webview tárolója nem elérhető, a téma csak erre a futásra marad.
  }
}

/** Indításkor: mentett téma, különben a rendszer világos/sötét alapértelmezése. */
export function initTheme(): void {
  let saved: string | null = null;
  try {
    saved = localStorage.getItem(STORAGE_KEY);
  } catch {
    saved = null;
  }
  applyTheme(findTheme(saved) ? saved! : defaultThemeId());
}
