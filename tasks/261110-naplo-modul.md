---
id: 261110-naplo-modul
cim: Napló modul (szessziók, időbélyeg, scratchpad)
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
A "nagy napló" Obsidian-modulként: gyors megnyitás, szessziók, scratchpad. A fő napi használati pont, ezért ezzel érdemes elsőként értéket adni.

## Kész, ha
- [ ] parancs, ami a mai naplót megnyitja (gyorsbillentyűre köthető)
- [ ] szesszió-szabály: új szesszió, ha ≥5 perce lezárt a jegyzet; fejléc 30 perc gépelési szünet után
- [ ] scratchpad: inline marker + mellette nyíló szerkesztő
- [ ] a beállítható időzítések a beállítási panelben
- [ ] `docs/DOCS.md` állapottábla frissítve

## Megjegyzések
A régi logika: `git show e1a2196:src/core/sessions.ts` és `src/modules/workspace/scratch.ts`. A vaultban már van egy Napló/ mappa trackerekkel és heatmappel; a modulnak ezekkel kompatibilisnek kell maradnia.

## Napló
- 2026-11-10 (claude): felvéve.
