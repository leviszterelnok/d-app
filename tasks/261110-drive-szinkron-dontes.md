---
id: 261110-drive-szinkron-dontes
cim: Google Drive szinkron: megoldás kiválasztása
statusz: nyitott
prioritas: magas
felelos:
ag:
letrehozta: claude
letrehozva: 2026-11-10
frissitve: 2026-11-10
fugg: []
---

## Cél
Eldönteni, hogyan kerül a vault tartalma Google Drive-ra és vissza, desktopon és mobilon is. A Tauri-verzió saját OAuth + Drive API volt; Obsidian-pluginként ez újragondolandó.

## Kész, ha
- [ ] a lehetőségek összevetve (alább), a felhasználó választott
- [ ] a döntés és az indok a `docs/DOCS.md` 7. szakaszában
- [ ] ha saját modul kell: külön feladat nyitva a megvalósításra

## Megjegyzések
Lehetőségek: (A) külső szinkron a vault mappára (Drive for desktop / rclone; mobilra külön megoldás), (B) saját Drive API-s modul `requestUrl`-lel (mobil OAuth kockázatos), (C) más szinkron (Obsidian Sync, Syncthing, git). Közösségi szinkron-pluginok Drive-támogatását ellenőrizni kell (aktuális állapot a webről). A régi Drive-vault logika: `git show e1a2196:src-tauri/src/drive.rs`.

## Napló
- 2026-11-10 (claude): felvéve.
