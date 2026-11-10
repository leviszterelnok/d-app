# D — fejlesztői dokumentáció

Élő dokumentum. Iterációnként frissítendő: érintett szakasz, változásnapló, ismert hiányosságok. A feladatok a `tasks/` mappában vannak.

## 1. Irány: Obsidian-plugin (döntés: 2026-11-10)

A D nem önálló app lesz, hanem **Obsidian-bővítmény**.

**Miért.** A Neovim-analógia: a gazdaprogram kész (markdown-renderelés, fájlkezelés, szerkesztő, mobil app, közösség), a D a rajta futó bővítménykészlet. A Tauri-verzió legkockázatosabb része (Android, szinkron, mobil UI) az Obsidianban már megvan.

**Amit veszítünk.** Az önálló app és a külön desktop/mobil UI. A saját Google-bejelentkezés, a PIN és a helyi titkostár nem viszi át magát; a Drive-szinkron újragondolandó (7. szakasz).

**Ami marad.** A cél és az élmény: billentyűzetközpontú, testreszabható, "full app" érzet. A modulok szerkezete: új funkció = új modul mappa + egy import, a meglévők átírása nélkül.

## 2. Stack (új)

- **Obsidian plugin API**, TypeScript, **esbuild** build. Kimenet: `main.js`, `manifest.json`, `styles.css`.
- **Szerkesztő:** Obsidian beépített CodeMirror 6 szerkesztője. A Vim-mód az Obsidian beállításában kapcsolható (Editor → Vim key bindings). A D saját viselkedése CM6-bővítményként (`registerEditorExtension`) vagy Obsidian-parancsként kerül be. A `codemirror` és `@codemirror/*` csomagokat nem csomagoljuk be, az Obsidiantól jönnek (`external` az esbuildben).
- **Fájlok és adat:** `app.vault` API. Az adat sima markdown + frontmatter a vaultban. D-specifikus rekordokhoz (pl. Define-tartományok) `.json` vagy `.md` fájl a vaultban, a pontos formátum nyitott (7. szakasz).
- **Mobil:** `isDesktopOnly: false`. Ezért nincs Node/Electron API (`fs`, `path`, `child_process`), hálózathoz `requestUrl`, fájlokhoz csak `app.vault`.
- **Opcionális:** Dataview a lekérdezésekhez, de a plugin logikája ne függjön tőle.
- **Repó-elrendezés (terv).** Az Obsidian-pluginok szokásos elrendezése, `manifest.json` a gyökérben:

```
manifest.json            id, name, version, minAppVersion, isDesktopOnly
package.json, tsconfig.json, esbuild.config.mjs
versions.json            plugin-verzió → minAppVersion
styles.css
src/main.ts              Plugin osztály; onload()-ban modulok regisztrálása
src/core/                közös: regiszter, konfig, segédek
src/modules/<modul>/     napló, define, tasks, parancsok …
src/modules/index.ts     az összes modul importja — új modul ide kerül
```

## 3. Funkciótérkép: régi (Tauri) → Obsidian

| Régi funkció | Obsidianban | Megjegyzés |
|---|---|---|
| Szerkesztő, vim-mód | beépített | a D-specifikus billentyűk CM6-extensionnel |
| Fájlfa, tabok, keresés | beépített | nem kell újraírni |
| Mobil UI | beépített | az eredeti cél is ez volt |
| Napló, szessziók | saját modul | szesszió-szabály: új szesszió ≥5 perce lezárt jegyzetnél; fejléc 30 perc gépelési szünet után |
| Define (tartomány, kategória) | saját modul | Visual kijelölés → név + kategória; változáskövetés |
| TODO / QTASK | saját modul | QTASK gyors, szekciócím-egyezésnél automatikusan törlődik |
| D-parancsok (`F2` + betű) | saját modul | **kockázat:** chord a vim-móddal; ellenőrizendő |
| Scratchpad | saját modul | inline marker + mellette nyíló szerkesztő |
| Google Drive vault, OAuth | **nyitott döntés** | 7. szakasz |
| PIN, mesterjelszó, titkostár | elmarad | az Obsidian vault nem titkosít; ha kell, külön modul |
| Témák (6 db) | CSS-snippet / Obsidian-téma | |
| Konfig (`D_profile/config.json`) | plugin beállítási panel (`data.json`) | |

A vaultban már működő dataviewjs-eszközök (hangulat-heatmap, szekciókereső, Napirend-nézet) a plugin előfutárai. A plugin kiválthatja vagy beágyazhatja őket.

## 4. Régi (Tauri) deploy-rendszer — archív

A régi kód és a régi `DOCS.md` a git-történetben él, a `main` utolsó kódos commitja: `e1a2196`. Visszanézés: `git worktree add ../d-regi e1a2196`.

**Stack:** Tauri 2 (Rust backend: Drive v3 REST, Google OAuth loopback + PKCE, PBKDF2-PIN, AES-256-GCM titkostár) + Vite/TypeScript frontend + CodeMirror 6 + `@replit/codemirror-vim`. App-azonosító: `hu.leviszterelnok.d`.

**Egységes CLI: `./deploy`** (Node 18+, függőség nélkül):

```bash
./deploy key set -s <client-secret> -k <client-id>   # Google OAuth kulcsok mentése
./deploy key show | clear                            # maszkolt megtekintés / törlés
./deploy setup                                       # előfeltétel-ellenőrzés + npm install
./deploy build <linux|windows|android> [-m release|debug] [-r]
./deploy debug [-r]                                  # Linux debug build, bundle nélkül
./deploy dev                                         # tauri dev, hot reload
./deploy run [-m release|debug]                      # utolsó desktop build indítása
./deploy icons logo.png                              # ikonok a forrás PNG-ből
./deploy clean [--all]                               # dist + target (--all: node_modules, android gen)
```

- **Kulcstár:** `~/.config/d-app/keys.json` (600-as jogok, repón kívül; felülírható `D_KEYS_FILE`-lal). A `-s`/`-k` kapcsoló egyszeri felülírás.
- **Kulcsok a buildben:** fordításkor a `D_GOOGLE_CLIENT_ID` / `D_GOOGLE_CLIENT_SECRET` környezeti változón át kerülnek a binárisba (`option_env!`), a repóba nem.
- **Build:** `npx tauri build` (debug: `--debug --no-bundle`), kimenet: `src-tauri/target/<mód>/d-app`. Windows build csak Windows gépen. Android: `tauri android init` az első buildkor, majd `tauri android build`, `-r`-rel `adb install -r`.
- **Előfeltételek:** Node 18+, Rust stable, Linuxon GTK3 + webkit2gtk-4.1 fejlesztőcsomag (Debian: `libwebkit2gtk-4.1-dev libgtk-3-dev build-essential`, Arch: `webkit2gtk-4.1 base-devel`), Androidhoz SDK/NDK + `adb`.
- **Állapot:** a `./deploy` útvonalakat Linux/Android/Windows célokon soha nem futtattuk végig.

## 5. Új deploy (terv)

A plugin deploye egyszerűbb: nincs kulcs a buildben, nincs natív bundle.

- `npm run build`: `tsc --noEmit` + esbuild → `main.js`.
- `npm run dev`: esbuild watch; a kimenet másolása `<vault>/.obsidian/plugins/d/` alá (a vault útvonal a `D_VAULT` környezeti változóból).
- Fejlesztés közben a Hot Reload közösségi plugin ajánlott.
- Kiadás: GitHub release (`main.js`, `manifest.json`, `styles.css`); telepítés BRAT-tal vagy kézzel.

Ezek még **nincsenek megírva**, lásd `tasks/261110-obsidian-plugin-vaz.md`.

## 6. Állapot

| Terület | Állapot |
|---|---|
| Irány (Obsidian-plugin) | eldöntve |
| Repó takarítása (kód a történetben, docs marad) | kész |
| Ügynök-szabályok, feladatrendszer | kész (`AGENTS.md`, `tasks/`) |
| Plugin váz (manifest, build, deploy) | **nincs** |
| Napló, Define, Tasks/QTASK modulok | **nincs** (a Tauri-kód mintának jó) |
| Drive-szinkron | **nincs, döntés kell** |
| F2-chord és Vim-integráció | **nincs, kockázatos** |

## 7. Ismert hiányosságok / nyitott kérdések

- **Drive-szinkron.** Lehetőségek: (A) külső szinkron a vault mappára (Drive for desktop / rclone desktopon; mobilon külön megoldás kell); (B) saját Drive API-s szinkronmodul `requestUrl`-lel, ennek mobil OAuth-folyamata kockázatos; (C) más szinkron (Obsidian Sync, Syncthing, git). A meglévő közösségi szinkron-pluginok Drive-támogatása ellenőrizendő. Eldöntendő a váz után.
- **F2-chord a Vim-módban.** Nem biztos, hogy a régi `F2` + betű parancsok ugyanúgy leképezhetők Obsidian Vim-módban. Prototípus kell.
- **Mobil Vim / gesztusok:** nincs megtervezve.
- **Adatformátum.** Define-tartomány és QTASK tárolása (frontmatter, külön fájl, `data.json`), ez a napló és a szinkron döntésével függ össze.
- **Migráció.** A Drive `D` mappájában lévő régi napló- és Define-fájlok vaultba hozása: import-lépés kell.
- **A régi kód** szerinti ismert hibák és hiányok (offline cache, scratchpad árva bejegyzések stb.) a régi `DOCS.md`-ben vannak (`git show e1a2196:docs/DOCS.md`); a portolásnál feladatként kell őket átvenni.

## 8. Változásnapló

- **0.3.0 (2026-11-10)** — irányváltás: Tauri-app helyett Obsidian-plugin. A kód törölve a `main`-ről (a története megmaradt, `e1a2196`), maradt a `docs/`. Új: `AGENTS.md`, `README.md`, `tasks/` feladatrendszer, többügynökös git-munkafolyamat.
- **0.1.0–0.2.10 (Tauri korszak)** — Tauri 2 + TS váz, `./deploy` CLI, témák, Google OAuth + PIN + titkostár, Drive vault, napló (szessziók, scratchpad), Define-tartományok, TODO/QTASK, D-parancsok, keresés. Részletes napló: `git show e1a2196:docs/DOCS.md`.
