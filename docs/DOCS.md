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
  core/themes.ts          témák (színek, font, élek) + CSS-változók alkalmazása, mentés
  modules/settings/       Beállítások nézet: stílusválasztó
  styles.css              váz-stílusok, a témák CSS-változóit használja
src-tauri/                backend (Rust)
  src/lib.rs              Tauri builder, parancs-regisztráció
  src/commands.rs         frontendnek hívható parancsok
  src/config.rs           fordítási idejű kulcsok (option_env!)
  tauri.conf.json         ablak, identifier, build beállítások
deploy                    egységes CLI: kulcsok, setup, build, debug, dev, run, icons, clean (Node, függőség nélkül)
```

### Bővítési szabály
Új funkció (nézet, mód, blokk, parancs) = **új modul mappa + egy import a `modules/index.ts`-ben**. A meglévő modulokat nem kell átírni. Új nézetet `registerView()`-val regisztrálunk (`core/registry.ts`).

## 3. Build és futtatás

Minden parancs a `./deploy` CLI-n megy. A Google-kulcsokat egyszer mentsd el; a repón kívül, `~/.config/d-app/keys.json`-ban tárolódnak (600-as jogok):

```bash
./deploy key set -s <client-secret> -k <client-id>   # mentés
./deploy key show                                    # maszkolt megtekintés
./deploy key clear                                   # törlés

./deploy setup                                       # előfeltételek ellenőrzése + npm install
./deploy build linux [-m debug] [-r]                 # desktop build, -r: indítás
./deploy build windows [-r]                          # Windows gépen
./deploy build android [-m debug] [-r]               # -r: adb install
./deploy debug [-r]                                  # Linux debug build (nincs bundle)
./deploy dev                                         # tauri dev, hot reload
./deploy run                                         # utolsó desktop build indítása
./deploy icons logo.png                              # ikonok a forrásból
./deploy clean [--all]                               # build-kimenet (--all: node_modules, android gen)
```

Egyszeri `-s`/`-k` kapcsolóval a mentett kulcs felülírható. A kulcsok fordításkor kerülnek a binárisba (`option_env!`), a repóba nem. Desktop OAuth kliensnél a titkot a Google nem tekinti igazi titoknak, de ettől még nem commitoljuk.

**Előfeltételek:** Node 18+ (a CLI függőség nélküli), Rust stable, Linuxon GTK3 + webkit2gtk-4.1 fejlesztőcsomag (`./deploy setup` mondja meg, mi hiányzik), Android-hez Android SDK/NDK és `adb`.

## 4. Állapot

| Terület | Állapot |
|---|---|
| Stack-választás | kész (Tauri 2 + TS) |
| Deploy CLI (`./deploy`) | kulcstár, setup, build/debug/dev/run/icons/clean váz kész; **nincs még lefuttatva fordításra** |
| Shell / nézetregiszter | váz kész |
| Szerkesztő (CodeMirror + vim) | alap kész, vim-mód alapbeállítással |
| Stílusok / Beállítások | 6 téma (Alap világos/sötét, Grafit, Óceán, Pixel, Freetime), választás mentve. A Pixel fontjai még nincsenek becsatolva (fallback). |
| Pixel-szerkesztő (atlas) | **nincs**, később tervezzük |
| Google OAuth / bejelentkezés | kész (desktop: loopback + PKCE), a fiók a kulcstárban |
| PIN | kész (PBKDF2, `D/D_profile/pin.json`), zárolás hibázás után. Profilkép **nincs** |
| Drive vault (D-mappa olvasás/írás) | kész, csak a `D` mappán belül; szinkron és cache **nincs** |
| Session-timestamp, fájlfa, scratchpad | **nincs** |
| TODO / QTASK / csoportosítás (`dX` parancsok) | **nincs** |
| Billentyűparancs-konfig (Drive-ban tárolt) | **nincs** |
| Mobil UI | **nincs** |

## 5. Ismert hiányosságok / nyitott kérdések

- **Nem fordítva / nem tesztelve:** a váz a környezetben nincs lefordítva; `npm install` és `cargo` build a te gépeden még nem futott le. Első lépés: `./deploy debug -s … -k …`.
- **Ikonok hiányoznak:** `src-tauri/icons/` még nincs. A logó (D stílusos fontban) után: `./deploy icons logo.png`.
- **Android:** `tauri android init` még nem futott; a `./deploy build android` ezt elvégzi, ha kell.
- **`-k` értelmezése:** feltételezésem: a "hosszú google oauth izé" az OAuth **kliens-azonosító** (client ID). Ha más, a `config.rs`-ben és a `deploy`-ban kell átnevezni.
- **Windows cross-compile:** jelenleg csak Windows gépen. Ha Linuxról kell, cargo-xwin vagy hasonló kell.
- **Bejelentkezés Linuxon:** secret service kell (gnome-keyring / KWallet), különben a fiók nem menthető. Build-függőség: `libdbus-1-dev`.
- **Bejelentkezés Androidon:** még nincs (a loopback és a kulcstár másképp működik).
- **PIN-zárolás:** a hibás próbálkozások számlálója memóriában van.
- **Kulcstár:** a kulcsok sima JSON-ban, 600-as jogokkal állnak. Titkosítás később, ha kell.
- **Vim-parancsok:** a `dX` (D-mód) parancsok és a csoportosítás még nincs; a CodeMirror vim-modul alapjai működnek.
- **Mobil billentyűzet / gesztusok:** nincs megtervezve.

## 6. Változásnapló

- **0.1.0 (váz)** — előző Flutter-alap törölve a `main`-ről (history megmaradt). Tauri 2 + TS váz, modul-regiszter, CodeMirror+vim szerkesztő alap, ez a dokumentáció.
- **0.1.1** — `build.sh` / `debug.sh` helyett egységes `./deploy` CLI: kulcstár (`key set/show/clear`), `setup`, `build`, `debug`, `dev`, `run`, `icons`, `clean`.
- **0.1.2** — téma-rendszer (`core/themes.ts`): 5 stílus, Beállítások nézetben választható, localStorage-ban mentve. A Pixel téma fontjai (Silkscreen, VT323) még nincsenek a repóban.
- **0.1.3** — új téma: „Freetime” (fekete alap, monospace címkék, halvány olajzöld, sötét bemenetek).
- **0.2.0** — Google bejelentkezés (loopback + PKCE, `drive.file` scope), refresh token a kulcstárban, PIN (PBKDF2, Drive-on), kijelentkezés és zárolás a Beállításokban, D-mappára korlátozott Drive-elérés (`vault_read` / `vault_write`).
