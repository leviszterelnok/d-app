# Munkafájlok (több AI-ügynök egy repón)

Minden ügynök (Claude web, VSCode Copilot, Codex, ChatGPT) a saját munkafájlját írja, nem a közös dokumentumot.

## Szabályok

- Fájlnév: `docs/work/<ügynök>-<téma>.md`, pl. `codex-napló-kereso.md`, `copilot-tasks-tároló.md`.
- Egy fájl = egy feladat. Benne: cél, döntések, lépések, kész/nyitott állapot.
- Ne írd át mások fájljait. Közös állapot csak a `docs/DOCS.md`-ben van, azt a merge után frissíti az, aki a feladatot lezárja.
- Ágnév: `claude/<téma>`, `codex/<téma>`, `copilot/<téma>` stb. Soha nem közvetlenül `main`-re.

## Lokális munka (Copilot / Codex / saját gép)

1. `git clone` a repót (vagy `git fetch origin && git checkout -b <ágnév> origin/main`).
2. Csak a saját `docs/work/` fájljába és a feladat kódjába dolgozz.
3. Commit (rövid, magyar üzenet) → `git fetch origin main` → `git push -u origin <ágnév>`.
4. A merge-et a felhasználó végzi.

## Sablon

```
# <téma>
Ügynök: <Claude web | Copilot | Codex | ChatGPT>
Ág: <ágnév>
Állapot: folyamatban | kész | blokkolt

## Cél
## Döntések
## Lépések
- [ ] ...
## Nyitott kérdések
```
