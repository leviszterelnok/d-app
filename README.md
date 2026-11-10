# D

A **D** a *define* szóból jön: személyes napló-, jegyzet- és feladatrendszer, amelynek célja, hogy a felhasználó jobban lássa és rendezze, mi történik az életében.

## Cél

- Átlagos napokon segítség: mai teendők, időpontok, gyors jegyzet.
- Hosszú távon egy modern napló, amelyből évek múlva is visszakereshető, mi történt és mit gondoltam.
- Fő elemek: **Taskek**, **Define** (kategorizált, elnevezett részletek), **Google Drive**, **QTASK** (gyors, törlődő feladatok), **nagy napló**.
- Az elvárt élmény: billentyűzetközpontú, Neovim-szerűen testreszabható, "full app" érzet.

## Rövid történet

1. **Eredet.** Az RSI-koncepció meghallásakor jött a felismerés, hogy az információ erős. Konkrét cél nem volt vele, de a mindennapokban és hosszú távon is hasznos lehet egy modern napló.
2. **Flutter-alap.** Az első váz, később törölve.
3. **Tauri 2 + TypeScript (0.1–0.2.10).** Saját desktop app: CodeMirror + vim szerkesztő, Google Drive vault, naplószessziók, Define-tartományok, TODO/QTASK, parancsok, témák. Linux, Windows, Android célokkal.
4. **2026-11: váltás Obsidianra.** A teljes app helyett Obsidian-bővítmény (plugin) lesz, mint a Neovim és a bővítményei: egy kiforrott gazdaprogramhoz építünk, nem egy új szerkesztőt írunk. A régi Tauri-kód a git-történetben él (`e1a2196`).

## Hol mi van

| Fájl / mappa | Tartalom |
|---|---|
| `AGENTS.md` | Szabályok minden AI-ügynöknek és a felhasználónak: hozzáállás, írásmód, git-munkafolyamat |
| `docs/DOCS.md` | Stack, döntések, régi deploy-rendszer, állapot, hiányosságok, változásnapló |
| `tasks/` | Feladatok (egy fájl egy feladat) és a szabályuk |
| `.agents/` | Helyi ügynök-klónok (gitignore-olt, nincs a repóban) |

Új ügynökként kezdd az `AGENTS.md`-vel.
