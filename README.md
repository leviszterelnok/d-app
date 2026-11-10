# D

A **D** a *define* szóból jön: személyes napló-, jegyzet- és feladatrendszer, amelynek célja, hogy a felhasználó jobban lássa és rendezze, mi történik az életében.

## Cél

- Átlagos napokon segítség: mai teendők, időpontok, gyors jegyzet.
- Hosszú távon egy modern napló, amelyből évek múlva is visszakereshető, mi történt és mit gondoltam.
- Fő elemek: **Taskek**, **Define** (kategorizált, elnevezett részletek), **Google Drive**, **QTASK** (gyors, törlődő feladatok), **nagy napló**.
- Az elvárt élmény: billentyűzetközpontú, Neovim-szerűen testreszabható, "full app" érzet.

## Verziók története

A projekt három korszakot élt át, mindegyik visszanézhető: `git worktree add ../d-regi <commit>`.

**Eredet.** Az RSI-koncepció meghallásakor jött a felismerés, hogy az információ erős. Konkrét cél nem volt vele, de a mindennapokban és hosszú távon is hasznos lehet egy modern napló.

### 1. Flutter (2026-11-08) · `a19a865` … `96c379e`

Android + Linux app, közvetlenül a Google Drive-ra építve (saját `D` mappa), mini "asztalként": desktopon ablakos teljes képernyős munkaterület és `Super+Space` app-indító, telefonon külön mobil kezdőképernyő.

- **Appok:** Fájlok, Szövegszerkesztő (Novident Editor, desktopon valódi Vim-emuláció), TODO (jegyzet, kategória, prioritás, határidő, emlékeztető, naptárnézet), Beállítások (8+ téma, profilkép, módosítható gyorsbillentyűk).
- **Belépés:** Google + közös PIN (sózott PBKDF2-ellenőrző a Drive-on).
- **Build:** `build.sh`, `debug.sh`. Csomagnév: `dev.dworkspace.d_app`.
- A régi README teljes Google Cloud / OAuth beállítási útmutatót tartalmaz (`git show 96c379e:README.md`). Ha újra Drive API kell, onnan érdemes kiindulni.

### 2. Tauri 2 + TypeScript (2026-11-09 – 11-10) · `41eb6c6` … `e1a2196`

A Flutter-alapot töröltük (`ca80820`), az új irány: napló-központú, VSCode-szerű, Vim-billentyűs szerkesztő (CodeMirror 6; indok: a Vim-mód és a billentyűzetközpontú szerkesztés ott kész). Rust backend, Linux/Windows/Android célokkal.

- **11-09:** váz és modulregiszter (`41eb6c6`), egységes `./deploy` CLI (`a3142d5`), témák (`5a8bedc`, `3b56cb0`), Google OAuth + PIN + D-mappára korlátozott Drive (`fe9c4ac`), napló, TODO/QTASK, helyi titkostár (`07505f3`), szessziók, keresés, scratchpad, D-parancsok (`b5b3a2a`).
- **11-10:** új belépési folyamat és ikon (`5f593b4`, `d3b4863`), workspace, Define-tartományok, offline kezelés (`807d7bc`), helyi napló-cache és szinkron (`2c2b39f`), navigáció, keresés, feladat-visszaállítás (`bfdc622`). Az utolsó kódverzió: `e1a2196` (0.2.10).
- A teljes platform-build (Linux/Android/Windows) ellenőrzés nélkül maradt.

### 3. Obsidian-plugin (2026-11-10 –) · `86b382a`

A teljes app helyett Obsidian-bővítmény, mint a Neovim és a bővítményei: kiforrott gazdaprogramhoz építünk, nem új szerkesztőt írunk. Jelenleg az irány eldöntve, a plugin váza még nincs meg. Részletek: `docs/DOCS.md`.

## Hol mi van

| Fájl / mappa | Tartalom |
|---|---|
| `AGENTS.md` | Szabályok minden AI-ügynöknek és a felhasználónak: hozzáállás, írásmód, git-munkafolyamat |
| `docs/DOCS.md` | Stack, döntések, régi deploy-rendszer, állapot, hiányosságok, változásnapló |
| `tasks/` | Feladatok (egy fájl egy feladat) és a szabályuk |
| `.agents/` | Helyi ügynök-klónok (gitignore-olt, nincs a repóban) |

Új ügynökként kezdd az `AGENTS.md`-vel.
