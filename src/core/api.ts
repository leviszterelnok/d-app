import { invoke } from "@tauri-apps/api/core";

/**
 * A backend parancsainak típusos burkolója. Minden hívás a Rust oldalon validál;
 * a frontend nem ad meg Drive-azonosítót, csak a D mappán belüli útvonalat.
 */

export interface AuthStatus {
  signedIn: boolean;
  email: string | null;
}

export interface PinStatus {
  exists: boolean;
}

export const api = {
  authStatus: () => invoke<AuthStatus>("auth_status"),
  authLogin: () => invoke<AuthStatus>("auth_login"),
  authLogout: () => invoke<void>("auth_logout"),
  pinStatus: () => invoke<PinStatus>("pin_status"),
  pinSet: (pin: string) => invoke<void>("pin_set", { pin }),
  pinVerify: (pin: string) => invoke<boolean>("pin_verify", { pin }),
  vaultRead: (path: string) => invoke<string | null>("vault_read", { path }),
  vaultWrite: (path: string, content: string) =>
    invoke<void>("vault_write", { path, content }),
};
