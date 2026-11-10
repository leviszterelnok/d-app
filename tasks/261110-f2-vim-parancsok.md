---
id: 261110-f2-vim-parancsok
cim: F2-chord és Vim-integráció prototípus
statusz: nyitott
prioritas: magas
felelos:
ag:
letrehozta: claude
letrehozva: 2026-11-10
frissitve: 2026-11-10
fugg: [261110-obsidian-plugin-vaz]
---

## Cél
Kiderül, hogy a régi `F2` + betű D-parancsok (`l`, `q`, `t`, `s`, `p`, Visual-ben `d`) leképezhetők-e az Obsidian Vim-módjában. Ez a legnagyobb kockázat a "feeling" szempontjából.

## Kész, ha
- [ ] prototípus: legalább egy `F2` + betű parancs működik NORMAL módban
- [ ] Visual kijelölésből `F2` + `d` elérhető a kijelölt tartománnyal
- [ ] döntés a `docs/DOCS.md` 7. szakaszában: megy / csak más billentyűvel megy / nem megy, és mi a tartalék

## Megjegyzések
Lehetséges utak: CM6 keymap-extension (`registerEditorExtension`), Vim-leképezés az Obsidian Vim-motorján át, vagy Obsidian-parancs + hotkey. Nem tudom előre, melyik működik; kipróbálni kell. A régi viselkedés: `git show e1a2196:docs/DOCS.md`.

## Napló
- 2026-11-10 (claude): felvéve.
