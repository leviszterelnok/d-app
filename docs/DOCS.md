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
  modules/auth/           Google-bejelentkezés, PIN, PIN-visszaállítás, hibaképernyő
  modules/workspace/      Napló, kategóriák, Define-tartományok, tabok és billentyűk
  modules/workspace/definitions.ts  Define-adatok, tartománydekorációk és pozíciókövetés
  modules/tasks/          TODO (kategóriák); QTASK csak D-parancsból hozható létre
  modules/workspace/scratch.ts, search.ts   naplóba illesztett scratchpad-előnézet, keresés
  core/tasks.ts           TODO/QTASK tároló, sorosított írás, szekció-alapú QTASK-törlés
  core/sessions.ts        napló-szesszió logika és a szesszió-fejléc kiemelése
  core/dcommands.ts       parancsok NORMAL módban F2 + parancsbillentyű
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
| Shell / nézetregiszter | kész: külön Főoldal, Define, Feladatok és Beállítások fülek; az aktív nézet megjelölése és fókuszba helyezése |
| Szerkesztő (CodeMirror + vim) | kész, vim-mód alapbeállítással; olvasható alapállapot, a fájl-tabokon szerkesztés-kapcsoló |
| Stílusok / Beállítások | 6 téma (Alap világos/sötét, Grafit, Óceán, Pixel, Freetime), választás mentve. A Pixel fontjai még nincsenek becsatolva (fallback). |
| Pixel-szerkesztő (atlas) | **nincs**, később tervezzük |
| Mesterjelszó / helyi titkostár | kész: AES-256-GCM, a fiók-token ebben van, nem az OS kulcstárban |
| Google OAuth / bejelentkezés | kész (desktop: loopback + PKCE); kulcs nélküli builden a bejelentkező jelzi a `./deploy key set` teendőt |
| PIN | kész (PBKDF2, `D_profile/pin.json`); hibás vagy régi, hosszt nem tároló felhőrekord automatikusan törlődik, majd új PIN állítható be |
| Profilkép | kész: saját kép (négyzetre vágva, ≤400 KB) vagy a Google-kép; `D_profile/avatar.json` |
| Drive vault (D-mappa olvasás/írás/lista/mkdir/törlés/átnevezés) | kész, csak a `D` mappán belül; szinkron és cache **nincs** |
| Napló | részleges: egyetlen rögzített buffer, `Alt+0`; munkamenetek külön Drive-fájlokban, egy folyamatos szerkesztőnézetben; régi `napló.md` automatikus szétbontása megnyitáskor |
| Define-böngésző | részleges: külön Define fül hierarchikus kategória- és fájlfával; a fájlfa a kategóriák között böngészhető, kategória átnevezhető; a Főoldalról eltávolítva |
| Define-tartomány | részleges: Visual kijelölés → `F2` `d` → kategória/név; a kijelölt naplórészlet Define-ként menthető és a Define-fából később megnyitható |
| TODO / QTASK | részleges: egy feladatnézet kategória-navigációval; feladat létrehozásakor prioritás/határidő, tárolt létrehozási idő; státuszok (folyamatban/megszakítva/kész), jobb oldali státusz- és prioritás-szűrő; QTASK csak `F2` + `q`-val |
| Parancsok | részleges: NORMAL módban `F2` után parancsbillentyű; az `F2` + `t` billentyűzetes feladatlétrehozó ablakot nyit; Visual kijelölésnél `F2` + `d` Define-t hoz létre |
| Szesszió (napló) | kész: megnyitáskor új szesszió, ha ≥5 perce nem volt bezárva (újranyitás-ablak); gépelés után 30 perc szünetnél vizuális jelölő kerül a fájl végi üres sorra |
| Keresés a jegyzetekben | kész (almappákkal együtt, sorszintű találatok) |
| Scratchpad | részleges: NORMAL módban `F2` + `p` új bejegyzést szúr a naplóba; a naplóban csak az első sor előnézete látszik, kattintásra vagy `F2` + `p`-re megnyílik mellette a szerkeszthető tab; a tartalom külön Drive-fájlban él |
| Konfig (billentyűk, időzítések) | kész: `D_profile/config.json` a Drive-on, Beállítások → D-parancsok és szesszió |
| Vizuális kijelölés fájlba csoportosítása, csoporthatárok módosítása | részleges: a tartomány létrehozása/követése megvan; meglévő tartományok újracsoportosítása és határainak külön parancsos szerkesztése **nincs** |
| Tartós, eszközök közti cache és offline szerkesztési szinkron | részleges: a függő feltöltések hálózati hiba után memóriában maradnak és újrapróbálhatók; újraindítás utáni tartós offline cache **nincs** |
| Billentyűzetes navigáció | részleges: `Alt+0` bármely nézetből a napló; `Alt+1..9` nézetváltás; `Alt+N`/nyilak tabváltás, `Alt+C` bezárás, `Ctrl+W` majd `h/j/k/l`; a gyorsbillentyűk magyarázata csak a főoldalon jelenik meg |
| Betöltési visszajelzés | kész az API-hívásokhoz globális felső sávval, plusz a hosszabb workspace/TODO/keresés folyamatok saját jelzésével |
| Ctrl+W ablak/panel navigáció | részleges: szerkesztőből `Ctrl+W`, majd `h/j/k/l`; teljes panelek közötti fókuszviselkedés még ellenőrizendő |
| Mobil UI (Obsidian-szerű navigáció/gyorsválasztó) | **nincs** |

## 5. Megvalósítási sorrend és nyitott hiányosságok

Az állapot nem jelenti azt, hogy az app a teljes specifikáció szerint kész. A hiányzó részeket a függőségeik és a napi használatra gyakorolt hatásuk szerint ebben a sorrendben kell megvalósítani:

1. **Define-adatok biztonságos kezelése:** meglévő tartomány újracsoportosítása, határainak gyors szerkesztése és teljes billentyűzetes workflow.
2. **Editor és adatfolytonosság:** desktop vizuális/interakciós ellenőrzés; helyi cache, újraindítás utáni offline feltöltés és ütközéskezelés.
3. **Gyors jegyzet- és feladatfolyamatok:** QTASK gyors megtekintése és ideiglenes törlés-visszaállítása; három másodperces, naplóvégi lista; TODO-értesítések és finomított kategóriák; section mód és kilépés a cím törlésekor.
4. **Fiókbeállítás és mobil:** teljes app-billentyűkötés Drive-szinkronja; egységes, kurzort megőrző beviteli párbeszédablakok; mobil gyorsválasztó, gesztusok, editor-elrendezés és lock.
5. **Kiadás előtti ellenőrzés:** Tauri desktopban vizuális/interakciós ellenőrzés, Linux/Android/Windows build és `./deploy` útvonalak kipróbálása.

## 6. Ismert hiányosságok / nyitott kérdések

- **Deploy és platform build:** a `./deploy` futtatási útvonalak Linux/Android/Windows célokon még nincsenek mind végigellenőrizve. Első lépés: `./deploy debug -s … -k …`.
- **Ikonok hiányoznak:** `src-tauri/icons/` még nincs. A logó (D stílusos fontban) után: `./deploy icons logo.png`.
- **Android:** `tauri android init` még nem futott; a `./deploy build android` ezt elvégzi, ha kell.
- **`-k` értelmezése:** feltételezésem: a "hosszú google oauth izé" az OAuth **kliens-azonosító** (client ID). Ha más, a `config.rs`-ben és a `deploy`-ban kell átnevezni.
- **Windows cross-compile:** jelenleg csak Windows gépen. Ha Linuxról kell, cargo-xwin vagy hasonló kell.
- **Rust ellenőrzés:** a helyi `cargo check` sikeres; ez nem helyettesíti a valós OAuth/Drive-hívások tesztelését.
- **Frontend runtime:** a TypeScript/Vite build önmagában nem igazolja a Tauri OAuth/Drive működését vagy a billentyű-interakciókat; ezeket Tauri desktopban kell validálni.
- **Titkostár:** `config_dir()/d-app/secrets.enc` (Linuxon `~/.config/d-app/`). Mesterjelszó nélkül nem nyílik meg. Elfelejtett mesterjelszó = a titkostár nem visszaállítható (`Kijelentkezés` törli).
- **Mesterjelszó-próbálkozások:** memóriában számolódnak, újraindításkor nullázódnak.
- **Bejelentkezés Androidon:** még nincs (a loopback és a titkostár másképp működik).
- **PIN-zárolás:** a hibás próbálkozások számlálója memóriában van.
- **Google/PIN belépés:** bejelentkezés nélkül Google OAuth szükséges. A hibás vagy régi, a PIN hosszát nem tároló felhőrekord automatikusan törlődik, és az app új PIN-t kér. A PIN mező 4–6 számjegyet fogad el; a PIN megjelenítése csak az aktuális bevitelt fedi fel.
- **Kulcsok a deploy CLI-ben:** `~/.config/d-app/keys.json` (600), sima JSON; ez a fordítási kulcstár, nem a felhasználói titkostár.
- **Vim-parancsok:** `D` + `l`/`q`/`t`/`s` NORMAL módban; Visual kijelölésből a külön `D` `d` chord regisztrál Define-t. A kis `d` globálisan Vim-operátor marad.
- **Naplómentés:** a napló egy buffer, de munkamenetenként külön fájlba kerül. Sikertelen feltöltés hálózat visszatérésekor újrapróbálódik; alkalmazás-újraindítás utáni offline feltöltés még nincs.
- **Scratchpad:** inline markerrel és mellette nyíló szerkesztővel működik; árva bejegyzések kezelése, törlés/visszaállítás és mobilos gyors megnyitás még nincs.
- **QTASK-automatikus törlés:** kész, szekciócím egyezésnél (mentéskor és `Ds`-nél). A TODO-értesítések még nincsenek.
- **Keresésből sorra ugrás** kész: a találat megnyitja a fájlt és kijelöli a sort; a napló sorszámai a szerkesztő tartalmához igazodnak.
- **Feladat törlésének visszavonása** kész: a legutóbb törölt feladat 8 másodpercig visszaállítható.
- **Szesszió-szabályok** értelmezése feltételezés: a 30 perc a gépelés nélküli idő, nem a nyitva töltött idő.
- **Parancsok:** NORMAL módban `F2` után `l`/`q`/`t`/`s`/`p`; Visual kijelölésnél `F2` + `d`; a mód és Vim-parancsmező az editor alján közös státuszsávot használ.
- **App-zárolás fókuszvesztésnél** még nincs.
- **Billentyűparancs-konfig Drive-szinkron:** csak a szerkesztőparancsok beállítása van meg; az Alt-kötések és a teljes appparancs-térkép még nincs.
- **Mobil billentyűzet / gesztusok:** nincs megtervezve.

## 7. Változásnapló

- **0.1.0 (váz)** — előző Flutter-alap törölve a `main`-ről (history megmaradt). Tauri 2 + TS váz, modul-regiszter, CodeMirror+vim szerkesztő alap, ez a dokumentáció.
- **0.1.1** — `build.sh` / `debug.sh` helyett egységes `./deploy` CLI: kulcstár (`key set/show/clear`), `setup`, `build`, `debug`, `dev`, `run`, `icons`, `clean`.
- **0.1.2** — téma-rendszer (`core/themes.ts`): 5 stílus, Beállítások nézetben választható, localStorage-ban mentve. A Pixel téma fontjai (Silkscreen, VT323) még nincsenek a repóban.
- **0.1.3** — új téma: „Freetime” (fekete alap, monospace címkék, halvány olajzöld, sötét bemenetek).
- **0.2.0** — Google bejelentkezés (loopback + PKCE, `drive.file` scope), refresh token a kulcstárban, PIN (PBKDF2, Drive-on), kijelentkezés és zárolás a Beállításokban, D-mappára korlátozott Drive-elérés (`vault_read` / `vault_write`).
- **0.2.1** — Mesterjelszó + helyi AES-256-GCM titkostár az OS kulcstár helyett. `D_profile` a Drive gyökerébe került (nem a `D` alá). Profilkép (saját vagy Google). Vault: lista, mappa-létrehozás, törlés.
- **0.2.2** — Napló nézet (fájlfa, tabok, session-időbélyeg, scratchpad, Alt-billentyűk, olvasható fájlok szerkesztés-kapcsolóval, debounce-olt mentés), TODO és QTASK nézet. Régi demo szerkesztő modul törölve.
- **0.2.3** — Szesszió-logika (újranyitás 5 perc, új szessziós fejléc 30 perc szünet után, fájl végi üres soron), keresés, scratchpad panel, D-parancsok (`Dl`/`Dq`/`Dt`/`Ds`), konfig a Drive-on (`D_profile/config.json`), QTASK szekció-alapú automatikus törlés. A TODO-nézet a `core/tasks.ts` sorosított rétegére épül.
- **0.2.4** — Belépőképernyő megújítva; a Google OAuth-kulcs hiánya egyértelmű beállítási útmutatót ad. A PIN megjeleníthető; hibás vagy régi PIN-rekord automatikusan törlődik, majd új PIN állítható be.
- **0.2.5** — Scratchpad alapból zárva, Alt+S-re nyílik/záródik; napló-időbélyegek valódi szövegként törlődnek, és csak NORMAL módban, üres sorokon, eltolás nélkül látszanak. A napló szerkesztője és fájlfülei jobban elkülönülnek.
- **0.2.6** — Workspace főoldal kategóriákkal; a Define fájlnézete csak választás után nyílik meg, a napló az első tab marad. Javított parancsok, közös Vim státusz/parancssáv és erősebb VS Code-szerű panelkeretek.
- **0.2.7** — Define-ben először a felső szintű csoportmappák látszanak, majd csoportválasztásra annak fájlfája; Alt+N és Alt+nyilak buffer-váltás, Alt+C az aktív nem-fő buffer bezárása.
- **0.2.8** — Define-tartományok `cats/` alatti JSON-rekordként, Visual `D` `d`-vel létrehozva; névjelölés és változáskövetés a naplóban; QTASK kikerült a TODO nézetből; kategória átnevezés, Ctrl+W h/j/k/l és alkalmazásszintű API betöltési sáv.
- **0.2.9** — Egyetlen rögzített, `Alt+0`-val elérhető naplóbuffer; a régi napló munkamenetekre migrálódik; munkamenetenként külön fájlba ment. A feladatok státusz/prioritás szerinti szűrése és billentyűzetes létrehozása.
- **0.2.10** — Jegyzetkeresési találat megnyitáskor a megfelelő sorra ugrik; a napló keresés közben egyszer dolgozódik fel, a találatok sorszáma igazodik a szerkesztőhöz, billentyűzettel is bejárhatók. A legutóbb törölt feladat 8 másodpercig visszaállítható.
