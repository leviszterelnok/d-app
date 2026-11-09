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
  core/api.ts             típusos wrapper a backend-parancsokra (ezen keresztül hívj mindent)
  core/editor.ts          CodeMirror + vim szerkesztő-factory (olvasható/szerkeszthető váltás)
  core/image.ts           profilkép: négyzetes kivágás, JPEG data URL
  core/themes.ts          témák (színek, font, élek) + CSS-változók alkalmazása, mentés
  modules/auth/           mesterjelszó, bejelentkezés, PIN, hibaképernyő
  modules/workspace/      Napló nézet: fájlfa, tabok, session-időbélyeg, scratchpad, Alt-billentyűk
  modules/tasks/          TODO (kategóriák) és QTASK (egy szavas, legfrissebb 10)
  modules/workspace/scratch.ts, search.ts   scratchpad panel, keresés
  core/tasks.ts           TODO/QTASK tároló, sorosított írás, szekció-alapú QTASK-törlés
  core/sessions.ts        napló-szesszió logika és a szesszió-fejléc kiemelése
  core/dcommands.ts       D-parancsok (vim ex-parancsra képezve)
  core/config.ts          felhasználói konfig (Drive: D_profile/config.json)
  modules/settings/       Beállítások: stílus, profilkép, zárolás, kijelentkezés
  styles.css              váz-stílusok, a témák CSS-változóit használja
src-tauri/                backend (Rust)
  src/lib.rs              Tauri builder, parancs-regisztráció
  src/api.rs              frontendnek hívható Tauri-parancsok (secrets/auth/pin/avatar/vault)
  src/secrets.rs          helyi titkostár: AES-256-GCM, mesterjelszóból PBKDF2-vel
  src/state.rs            AppState, munkamenet, próbálkozás-számláló (AttemptGuard)
  src/auth.rs             Google OAuth (loopback + PKCE), token-frissítés
  src/drive.rs            Drive v3 REST, útvonal-ellenőrzés, D-mappára korlátozott műveletek
  src/pin.rs              PIN (PBKDF2, D_profile/pin.json)
  src/profile.rs          profilkép (saját kép vagy Google-kép), D_profile/avatar.json
  src/commands.rs         app_info parancs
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
| Szerkesztő (CodeMirror + vim) | kész, vim-mód alapbeállítással; olvasható alapállapot, a fájl-tabokon szerkesztés-kapcsoló |
| Stílusok / Beállítások | 6 téma (Alap világos/sötét, Grafit, Óceán, Pixel, Freetime), választás mentve. A Pixel fontjai még nincsenek becsatolva (fallback). |
| Pixel-szerkesztő (atlas) | **nincs**, később tervezzük |
| Mesterjelszó / helyi titkostár | kész: AES-256-GCM, a fiók-token ebben van, nem az OS kulcstárban |
| Google OAuth / bejelentkezés | kész (desktop: loopback + PKCE), a titkostárban |
| PIN | kész (PBKDF2, `D_profile/pin.json`), zárolás hibázás után |
| Profilkép | kész: saját kép (négyzetre vágva, ≤400 KB) vagy a Google-kép; `D_profile/avatar.json` |
| Drive vault (D-mappa olvasás/írás/lista/mkdir/törlés) | kész, csak a `D` mappán belül; szinkron és cache **nincs** |
| Napló (session-időbélyeg, fájlfa, tabok, scratchpad) | kész: `napló.md` mindig az első tab, minden megnyitáskor `## ÉÉÉÉ-HH-NN ÓÓ:PP` fejléc; `scratchpad.md`; Alt+0 / Alt+1–9 / Alt+c |
| TODO / QTASK | kész (alap): `todo.json` kategóriákkal, `qtasks.json` (egy szó, Enter, legfrissebb 10) |
| D-mód parancsok (`dl`, `dq`, `dt`, `ds`) | kész (vim normál módban, ex-parancsra képezve): `dl` zárolás, `dq` kurzor alatti szó QTASK-ként, `dt` aktuális sor TODO-ként, `ds` aktuális sor szekciócím (`## …`) |
| Szesszió (napló) | kész: megnyitáskor új szesszió, ha ≥5 perce nem volt bezárva (újranyitás-ablak); gépelés után 30 perc szünetnél új szessziós fejléc a fájl végi üres sorra |
| Keresés a jegyzetekben | kész (almappákkal együtt, sorszintű találatok) |
| Scratchpad | kész: `scratchpad.md`, asztalin vékony jobb oszlop, mobilon vízszintesen görgethető sáv a napló mellett |
| Konfig (billentyűk, időzítések) | kész: `D_profile/config.json` a Drive-on, Beállítások → D-parancsok és szesszió |
| Szakasz-csoportosítás, vizuális módú csoportosítás | **nincs** |
| Billentyűparancs-konfig (Drive-ban tárolt) | **nincs** |
| Mobil UI | **nincs** |

## 5. Ismert hiányosságok / nyitott kérdések

- **Nem fordítva / nem tesztelve:** a váz a környezetben nincs lefordítva; `npm install` és `cargo` build a te gépeden még nem futott le. Első lépés: `./deploy debug -s … -k …`.
- **Ikonok hiányoznak:** `src-tauri/icons/` még nincs. A logó (D stílusos fontban) után: `./deploy icons logo.png`.
- **Android:** `tauri android init` még nem futott; a `./deploy build android` ezt elvégzi, ha kell.
- **`-k` értelmezése:** feltételezésem: a "hosszú google oauth izé" az OAuth **kliens-azonosító** (client ID). Ha más, a `config.rs`-ben és a `deploy`-ban kell átnevezni.
- **Windows cross-compile:** jelenleg csak Windows gépen. Ha Linuxról kell, cargo-xwin vagy hasonló kell.
- **Rust nincs fordítva:** a sandboxban nincs GTK/webkit2gtk, így a `cargo check` nem futott le. A backend kód (különösen a crate-API-k: `pbkdf2`, `aes-gcm`, `reqwest` 0.12, `open`, `url`) memóriából íródott; az első fordítás hibázhat.
- **Frontend:** `tsc --noEmit` lefut; a vite build és a tényleges futás még nem volt kipróbálva.
- **Titkostár:** `config_dir()/d-app/secrets.enc` (Linuxon `~/.config/d-app/`). Mesterjelszó nélkül nem nyílik meg. Elfelejtett mesterjelszó = a titkostár nem visszaállítható (`Kijelentkezés` törli).
- **Mesterjelszó-próbálkozások:** memóriában számolódnak, újraindításkor nullázódnak.
- **Bejelentkezés Androidon:** még nincs (a loopback és a titkostár másképp működik).
- **PIN-zárolás:** a hibás próbálkozások számlálója memóriában van.
- **Kulcsok a deploy CLI-ben:** `~/.config/d-app/keys.json` (600), sima JSON; ez a fordítási kulcstár, nem a felhasználói titkostár.
- **Vim-parancsok:** a `dX` (D-mód) parancsok és a csoportosítás még nincs; a CodeMirror vim-modul alapjai működnek.
- **QTASK-automatikus törlés:** kész, szekciócím egyezésnél (mentéskor és `ds`-nél). A TODO-értesítések még nincsenek.
- **Keresésből a sorra ugrás** még nincs: a találat csak a fájlt nyitja meg.
- **Szesszió-szabályok** értelmezése feltételezés: a 30 perc a gépelés nélküli idő, nem a nyitva töltött idő.
- **D-parancsok tesztelése:** a vim-mappelés (`Vim.map`, `Vim.defineEx`) a @replit/codemirror-vim API-jára épül, ez még nincs kipróbálva.
- **App-zárolás fókuszvesztésnél** még nincs.
- **Billentyűparancs-konfig Drive-szinkron** még nincs.
- **Mobil billentyűzet / gesztusok:** nincs megtervezve.

## 6. Változásnapló

- **0.1.0 (váz)** — előző Flutter-alap törölve a `main`-ről (history megmaradt). Tauri 2 + TS váz, modul-regiszter, CodeMirror+vim szerkesztő alap, ez a dokumentáció.
- **0.1.1** — `build.sh` / `debug.sh` helyett egységes `./deploy` CLI: kulcstár (`key set/show/clear`), `setup`, `build`, `debug`, `dev`, `run`, `icons`, `clean`.
- **0.1.2** — téma-rendszer (`core/themes.ts`): 5 stílus, Beállítások nézetben választható, localStorage-ban mentve. A Pixel téma fontjai (Silkscreen, VT323) még nincsenek a repóban.
- **0.1.3** — új téma: „Freetime” (fekete alap, monospace címkék, halvány olajzöld, sötét bemenetek).
- **0.2.0** — Google bejelentkezés (loopback + PKCE, `drive.file` scope), refresh token a kulcstárban, PIN (PBKDF2, Drive-on), kijelentkezés és zárolás a Beállításokban, D-mappára korlátozott Drive-elérés (`vault_read` / `vault_write`).
- **0.2.1** — Mesterjelszó + helyi AES-256-GCM titkostár az OS kulcstár helyett. `D_profile` a Drive gyökerébe került (nem a `D` alá). Profilkép (saját vagy Google). Vault: lista, mappa-létrehozás, törlés.
- **0.2.3** — Szesszió-logika (újranyitás 5 perc, új szessziós fejléc 30 perc szünet után, fájl végi üres soron), keresés, scratchpad panel, D-parancsok (`dl`/`dq`/`dt`/`ds`), konfig a Drive-on (`D_profile/config.json`), QTASK szekció-alapú automatikus törlés. A TODO-nézet a `core/tasks.ts` sorosított rétegére épül.
- **0.2.2** — Napló nézet (fájlfa, tabok, session-időbélyeg, scratchpad, Alt-billentyűk, olvasható fájlok szerkesztés-kapcsolóval, debounce-olt mentés), TODO és QTASK nézet. Régi demo szerkesztő modul törölve.
