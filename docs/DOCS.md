# D — fejlesztői dokumentáció

Élő dokumentum. Minden iterációnál frissítendő: érintett szakasz, változásnapló, ismert hiányosságok.

## 1. Stack (döntés)

**Tauri 2 + TypeScript frontend, Rust backend.**

- **Frontend:** Vite + TypeScript. Szövegszerkesztő: CodeMirror 6 + `@replit/codemirror-vim`.
- **Backend (Rust):** Google Drive kommunikáció, OAuth, fájl-cache, PIN, később titkosítás.
- **Desktop:** Linux / Windows natív bundle a Tauri-ból.
- **Android:** ugyanaz a frontend a Tauri mobile-ján (`tauri android`). Ez a legkockázatosabb rész; ha nem érett, fallback: Capacitor ugyanarra a webes kódra.

Miért: a vim-mód és a billentyűzetközpontú szerkesztő a CodeMirror-ral van kész; a rendszerszintű logika Rustban marad explicit.

## 2. Struktúra

```
src/                      frontend (TypeScript)
  main.ts                 belépési pont
  app/app.ts              shell: nézetváltó
  core/registry.ts        modul-regiszter (nézetek regisztrálnak magukat)
  modules/index.ts        az összes modul importja — új modul ide kerül
  modules/editor/         szövegszerkesztő nézet (CodeMirror + vim)
  styles.css              témaváltozók (CSS custom properties)
src-tauri/                backend (Rust)
  src/lib.rs              Tauri builder, parancs-regisztráció
  src/commands.rs         frontendnek hívható parancsok
  src/config.rs           fordítási idejű kulcsok (option_env!)
  tauri.conf.json         ablak, identifier, build beállítások
build.sh                  linux | android | windows build
debug.sh                  linux debug build (csak Linux)
```

### Bővítési szabály
Új funkció (nézet, mód, blokk, parancs) = **új modul mappa + egy import a `modules/index.ts`-ben**. A meglévő modulokat nem kell átírni. Új nézetet `registerView()`-val regisztrálunk (`core/registry.ts`).

## 3. Build és futtatás

Kötelező kapcsolók: `-s/--client-secret` (Google OAuth kliens-titok), `-k/--key` (OAuth kliens-azonosító).
Opcionális: `-r/--run`.

```bash
./build.sh linux   -s "$SECRET" -k "$CLIENT_ID" [-r]
./build.sh windows -s "$SECRET" -k "$CLIENT_ID" [-r]   # Windows gépen
./build.sh android -s "$SECRET" -k "$CLIENT_ID" [-r]   # adb-vel telepít -r esetén
./debug.sh         -s "$SECRET" -k "$CLIENT_ID" [-r]   # csak Linux
```

A kulcsok fordításkor kerülnek a binárisba (`option_env!`), a repóba nem. Desktop OAuth kliensnél a titkot a Google nem tekinti igazi titoknak, de ettől még nem commitoljuk.

**Fejlesztői előfeltételek:** Node 22+, Rust (stable), Tauri Linux-függőségek (webkit2gtk-4.1 stb.), Android-hez Android SDK/NDK + `tauri android init`.

## 4. Állapot

| Terület | Állapot |
|---|---|
| Stack-választás | kész (Tauri 2 + TS) |
| Build-scriptek (`build.sh`, `debug.sh`) | váz kész, kulcs-átadás kész |
| Shell / nézetregiszter | váz kész |
| Szerkesztő (CodeMirror + vim) | alap kész, vim-mód alapbeállítással |
| Google OAuth / bejelentkezés | **nincs** |
| PIN és profilkép | **nincs** |
| Drive szinkron és cache | **nincs** |
| Session-timestamp, fájlfa, scratchpad | **nincs** |
| TODO / QTASK / csoportosítás (`dX` parancsok) | **nincs** |
| Billentyűparancs-konfig (Drive-ban tárolt) | **nincs** |
| Mobil UI | **nincs** |

## 5. Ismert hiányosságok / nyitott kérdések

- **Nem fordítva / nem tesztelve:** a váz a környezetben nincs lefordítva; `npm install` és `cargo` build a te gépeden még nem futott le. Első lépés: `./debug.sh -s … -k …`.
- **Ikonok hiányoznak:** `src-tauri/icons/` még nincs. A logó (D stílusos fontban) után: `npx tauri icon <logo.png>`.
- **Android:** `tauri android init` még nem futott; a `build.sh android` ezt elvégzi, ha kell.
- **`-k` értelmezése:** feltételezésem: a "hosszú google oauth izé" az OAuth **kliens-azonosító** (client ID). Ha más, a `config.rs`-ben és a `build.sh`-ban kell átnevezni.
- **Windows cross-compile:** jelenleg csak Windows gépen. Ha Linuxról kell, cargo-xwin vagy hasonló kell.
- **Vim-parancsok:** a `dX` (D-mód) parancsok és a csoportosítás még nincs; a CodeMirror vim-modul alapjai működnek.
- **Mobil billentyűzet / gesztusok:** nincs megtervezve.

## 6. Változásnapló

- **0.1.0 (váz)** — előző Flutter-alap törölve a `main`-ről (history megmaradt). Tauri 2 + TS váz, modul-regiszter, CodeMirror+vim szerkesztő alap, `build.sh` / `debug.sh`, ez a dokumentáció.
