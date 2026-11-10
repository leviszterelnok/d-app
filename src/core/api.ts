import { invoke } from "@tauri-apps/api/core";

export const API_LOADING_EVENT = "d:api-loading";
let inFlight = 0;
const pendingUploads = new Set<string>();
const vaultCache = new Map<string, { expires: number; value: Promise<unknown> }>();
const CACHE_TTL_MS = 1500;

function cached<T>(key: string, load: () => Promise<T>): Promise<T> {
  const hit = vaultCache.get(key);
  if (hit && hit.expires > Date.now()) return hit.value as Promise<T>;
  const pending = load().then((value) => {
  vaultCache.set(key, { expires: Date.now() + CACHE_TTL_MS, value: Promise.resolve(value) });
    return value;
  });
  vaultCache.set(key, { expires: Date.now() + CACHE_TTL_MS, value: pending });
  return pending;
}

function invalidateVault(path: string): void {
  // Vault operations are relatively infrequent; clearing this small cache keeps
  // directory listings and reads coherent across create/rename/delete actions.
  void path;
  vaultCache.clear();
}

function publishLoading(): void {
  window.dispatchEvent(new CustomEvent<number>(API_LOADING_EVENT, {
    detail: inFlight + pendingUploads.size,
  }));
}

export function setPendingUpload(path: string, pending: boolean): void {
  if (pending) pendingUploads.add(path);
  else pendingUploads.delete(path);
  publishLoading();
}

function trackedInvoke<T>(command: string, args?: Record<string, unknown>): Promise<T> {
  inFlight++;
  publishLoading();
  return invoke<T>(command, args).finally(() => {
    inFlight = Math.max(0, inFlight - 1);
    publishLoading();
  });
}

/**
 * A backend parancsainak típusos burkolója. A Rust oldal validál minden útvonalat;
 * a frontend soha nem ad meg Drive-azonosítót, csak a D mappán belüli útvonalat.
 */

export interface AuthStatus {
  signedIn: boolean;
  email: string | null;
}

export interface AppInfo {
  name: string;
  version: string;
  googleConfigured: boolean;
}

export interface PinStatus {
  exists: boolean;
}

export interface VaultEntry {
  name: string;
  folder: boolean;
}

export const api = {
  appInfo: () => trackedInvoke<AppInfo>("app_info"),
  authStatus: () => trackedInvoke<AuthStatus>("auth_status"),
  authLogin: () => trackedInvoke<AuthStatus>("auth_login"),
  authLogout: () => trackedInvoke<void>("auth_logout"),

  pinStatus: () => trackedInvoke<PinStatus>("pin_status"),
  pinSet: (pin: string) => trackedInvoke<void>("pin_set", { pin }),
  pinVerify: (pin: string) => trackedInvoke<boolean>("pin_verify", { pin }),

  avatarGet: () => trackedInvoke<string | null>("avatar_get"),
  avatarSet: (dataUrl: string | null) => trackedInvoke<void>("avatar_set", { dataUrl }),

  configRead: () => trackedInvoke<string | null>("config_read"),
  configWrite: (content: string) => trackedInvoke<void>("config_write", { content }),

  vaultList: (path: string) => cached(`list:${path}`, () => trackedInvoke<VaultEntry[]>("vault_list", { path })),
  vaultRead: (path: string) => cached(`read:${path}`, () => trackedInvoke<string | null>("vault_read", { path })),
  vaultWrite: async (path: string, content: string) => {
    await trackedInvoke<void>("vault_write", { path, content });
    invalidateVault(path);
  },
  vaultMkdir: async (path: string) => {
    await trackedInvoke<void>("vault_mkdir", { path });
    invalidateVault(path);
  },
  vaultDelete: async (path: string) => {
    await trackedInvoke<void>("vault_delete", { path });
    invalidateVault(path);
  },
  vaultRename: async (path: string, newName: string) => {
    await trackedInvoke<void>("vault_rename", { path, newName });
    invalidateVault(path);
    invalidateVault(path.slice(0, path.lastIndexOf("/")));
  },
};
