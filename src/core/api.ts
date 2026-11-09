import { invoke } from "@tauri-apps/api/core";

/**
 * A backend parancsainak típusos burkolója. A Rust oldal validál minden útvonalat;
 * a frontend soha nem ad meg Drive-azonosítót, csak a D mappán belüli útvonalat.
 */

export interface SecretsStatus {
  hasStore: boolean;
}

export interface AuthStatus {
  signedIn: boolean;
  email: string | null;
}

export interface PinStatus {
  exists: boolean;
}

export interface VaultEntry {
  name: string;
  folder: boolean;
}

export const api = {
  secretsStatus: () => invoke<SecretsStatus>("secrets_status"),
  secretsSetup: (master: string) => invoke<void>("secrets_setup", { master }),
  secretsUnlock: (master: string) => invoke<void>("secrets_unlock", { master }),

  authStatus: () => invoke<AuthStatus>("auth_status"),
  authLogin: () => invoke<AuthStatus>("auth_login"),
  authLogout: () => invoke<void>("auth_logout"),

  pinStatus: () => invoke<PinStatus>("pin_status"),
  pinSet: (pin: string) => invoke<void>("pin_set", { pin }),
  pinVerify: (pin: string) => invoke<boolean>("pin_verify", { pin }),

  avatarGet: () => invoke<string | null>("avatar_get"),
  avatarSet: (dataUrl: string | null) => invoke<void>("avatar_set", { dataUrl }),

  configRead: () => invoke<string | null>("config_read"),
  configWrite: (content: string) => invoke<void>("config_write", { content }),

  vaultList: (path: string) => invoke<VaultEntry[]>("vault_list", { path }),
  vaultRead: (path: string) => invoke<string | null>("vault_read", { path }),
  vaultWrite: (path: string, content: string) => invoke<void>("vault_write", { path, content }),
  vaultMkdir: (path: string) => invoke<void>("vault_mkdir", { path }),
  vaultDelete: (path: string) => invoke<void>("vault_delete", { path }),
};
