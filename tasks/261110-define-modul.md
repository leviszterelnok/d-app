---
id: 261110-define-modul
cim: Define modul (kijelölésből elnevezett, kategorizált részlet)
statusz: nyitott
prioritas: kozepes
felelos:
ag:
letrehozta: claude
letrehozva: 2026-11-10
frissitve: 2026-11-10
fugg: [261110-obsidian-plugin-vaz, 261110-f2-vim-parancsok]
---

## Cél
Kijelölt szövegrészből Define-t csinálni (név + kategória), hierarchikus kategóriákkal, változáskövetéssel a naplóban és böngészővel.

## Kész, ha
- [ ] kijelölés → név + kategória → tárolás
- [ ] a tartomány követi a szöveg változásait a naplóban
- [ ] böngésző: kategóriafa, megnyitás
- [ ] adatformátum eldöntve és a `docs/DOCS.md`-ben leírva

## Megjegyzések
Az adatformátum (frontmatter / külön fájl / `data.json`) nyitott kérdés, a szinkron döntésével függ össze. Régi logika: `git show e1a2196:src/modules/workspace/definitions.ts`.

## Napló
- 2026-11-10 (claude): felvéve.
