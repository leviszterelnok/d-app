import { api } from "./api";

/**
 * Felhasználói konfig: D-parancsok billentyűi és szesszió-időzítések.
 * A `D_profile/config.json`-ban él a Drive-on, így minden eszközön ugyanaz.
 */

export const D_COMMANDS = ["lock", "qtask", "task", "section", "scratchpad"] as const;
export type DCommand = (typeof D_COMMANDS)[number];
export const D_COMMAND_PREFIX = "F2";

export interface Config {
  /** Például { "F2q": "qtask" } — NORMAL módban az előtag, majd a parancsbillentyű. */
  keybinds: Record<string, DCommand>;
  session: {
    /** Ennyi percen belüli újranyitás még ugyanaz a szesszió. */
    resumeMin: number;
    /** Ennyi perc gépelés nélkül után a következő gépelés új szessziót indít. */
    idleMin: number;
  };
}

export const DEFAULT_CONFIG: Config = {
  keybinds: {
    F2l: "lock",
    F2q: "qtask",
    F2t: "task",
    F2s: "section",
    F2p: "scratchpad",
  },
  session: { resumeMin: 5, idleMin: 30 },
};

let current: Config = DEFAULT_CONFIG;
let loading: Promise<Config> | null = null;

function isCommand(value: unknown): value is DCommand {
  return typeof value === "string" && (D_COMMANDS as readonly string[]).includes(value);
}

function positive(value: unknown, fallback: number): number {
  return typeof value === "number" && Number.isFinite(value) && value > 0 ? value : fallback;
}

/** A nyers JSON-ból érvényes konfigot készít; ismeretlen vagy hibás mezőt alapértékre cserél. */
export function parseConfig(raw: unknown): Config {
  const obj = typeof raw === "object" && raw !== null ? (raw as Record<string, unknown>) : {};

  const keybinds: Record<string, DCommand> = { ...DEFAULT_CONFIG.keybinds };
  const binds = typeof obj.keybinds === "object" && obj.keybinds !== null ? (obj.keybinds as Record<string, unknown>) : DEFAULT_CONFIG.keybinds;
  for (const [key, command] of Object.entries(binds)) {
    const normalized = /^d[a-z]$/i.test(key)
      ? `${D_COMMAND_PREFIX}${key[1].toLowerCase()}`
      : key.toLowerCase();
    if (/^f2[a-z]$/.test(normalized) && isCommand(command)) keybinds[normalized] = command;
  }

  const session = typeof obj.session === "object" && obj.session !== null ? (obj.session as Record<string, unknown>) : {};
  return {
    keybinds,
    session: {
      resumeMin: positive(session.resumeMin, DEFAULT_CONFIG.session.resumeMin),
      idleMin: positive(session.idleMin, DEFAULT_CONFIG.session.idleMin),
    },
  };
}

/** Betölti a konfigot a Drive-ról (egyszer). Hiba esetén az alapértékkel dolgozik. */
export function ensureConfig(): Promise<Config> {
  loading ??= (async () => {
    try {
      const raw = await api.configRead();
      current = raw ? parseConfig(JSON.parse(raw)) : DEFAULT_CONFIG;
    } catch (error) {
      console.error("konfig betöltési hiba", error);
      current = DEFAULT_CONFIG;
    }
    return current;
  })();
  return loading;
}

export function getConfig(): Config {
  return current;
}

export async function saveConfig(next: Config): Promise<void> {
  const clean = parseConfig(next);
  await api.configWrite(JSON.stringify(clean, null, 2));
  current = clean;
}
