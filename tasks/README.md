# Feladatrendszer

Egy fájl = egy feladat. Nincs közös index, ezért az ügynökök nem ütköznek egymással. A felhasználó is ide írja, amit akar.

## Név és azonosító

`tasks/<ééhhnn>-<rovid-nev>.md`, pl. `tasks/261110-obsidian-plugin-vaz.md`. A fájlnév törzse az azonosító, az ágnevekben és commit-üzenetekben is ez szerepel (`codex/261110-naplo-szesszio`, `261110-naplo-szesszio: szesszió-fejléc`). Dátumalapú, így két ügynök nem foglalhatja le ugyanazt a számot.

## Státuszok

`nyitott` → `folyamatban` → `review` → `kesz`. Mellékág: `blokkolt` (írd be a `Napló` szakaszba, mi akasztja).

| Státusz | Jelentés | Ki állítja |
|---|---|---|
| `nyitott` | felvéve, senki nem dolgozik rajta | aki felveszi |
| `folyamatban` | valaki dolgozik rajta (`felelos`, `ag` kitöltve) | a felelős |
| `review` | kész, az ág rebase-elve, merge-re vár | a felelős |
| `kesz` | merge-elve | a felhasználó vagy a következő ügynök |
| `blokkolt` | külső ok miatt áll | bárki |

## Foglalás

Feladat felvétele = kis, külön commit a `tasks/` alatt (`statusz: folyamatban`, `felelos`, `ag`), közvetlenül `main`-re pusholva pull után. Ha a push elutasításra kerül, valaki megelőzött: pullolj, és válassz másik feladatot (részletek: `AGENTS.md`).

## Áttekintés

A listát nem kézzel vezetjük, lekérdezzük:

```bash
grep -H '^statusz:' tasks/2*.md              # minden feladat státusza
grep -l '^statusz: folyamatban' tasks/2*.md  # ami épp megy
```

## Gyors felvétel: `inbox.md`

Ha nincs időd kidolgozni (vagy a felhasználó csak ledobja), egy sor az `inbox.md`-be. Az első szabad ügynök külön feladatfájllá dolgozza ki, és törli az inbox-sort. Csak sort fűzz hozzá, mást ne írj át.

## Sablon

```markdown
---
id: 261110-pelda
cim: Rövid, cselekvő cím
statusz: nyitott
prioritas: magas | kozepes | alacsony
felelos:
ag:
letrehozta: felhasznalo | claude | codex | copilot | chatgpt
letrehozva: 2026-11-10
frissitve: 2026-11-10
fugg: []
---

## Cél
Mit és miért (1–3 mondat).

## Kész, ha
- [ ] ellenőrizhető feltétel

## Megjegyzések
Döntések, kontextus, hivatkozások a `docs/DOCS.md`-re.

## Napló
- 2026-11-10 (claude): mi történt, mi maradt.
```

A `Napló` szakaszba dátummal soronként írunk (csak hozzáfűzés), így több ügynök sem ír ugyanarra a sorra. Lezáráskor a `DOCS.md`-t is frissítsd (`AGENTS.md`).
