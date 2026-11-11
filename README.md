# D

A D egy személyes napló app kísérlete. A mostani cél egy kis, saját Rust alkalmazás, amit lépésenként építünk. Első mérföldkő: egy ablak és egy írható szövegmező.

## Futtatás

Szükséges: Rust stable és Cargo. Linuxon grafikus felület is kell; az `eframe` natív ablakhoz a winitet, rajzoláshoz alapértelmezetten a wgpu-t használja.

```sh
cargo run
```

## Stack

- Rust 2024 edition
- `egui` felület, `eframe` natív alkalmazáskeret

A szöveg jelenleg csak memóriában él: az ablak bezárásakor elveszik. Ez szándékos első lépés; mentést később, külön kis feladatként adunk hozzá.

## Projekt története

A repó korábbi korszakai Gitben visszanézhetők; az alábbiak röviden összefoglalják az irányváltásokat.

- **Flutter (2026-11-08, `a19a865`–`96c379e`):** Androidra és Linuxra készült, Google Drive-központú személyes munkaterület, fájlokkal, naplóval és feladatokkal.
- **Tauri 2 + TypeScript (2026-11-09–10, `41eb6c6`–`e1a2196`):** saját napló app CodeMirror szerkesztővel és Rust backenddel. Sok funkció bekerült, de a teljes platformos buildet nem ellenőriztük.
- **Obsidian-bővítmény (2026-11-10, `86b382a`–`479db2a`):** a saját app helyett Obsidianra épülő plugin lett a terv. A plugin-váz és a működő funkciók nem készültek el; az irányváltás nem vált be, ezért ezt lezárt kísérletnek tekintjük. A commitok: `86b382a` (irányváltás és dokumentáció), `479db2a` (a kiinduló feladatok törlése és a README történeti összefoglalója).
- **Rust + egui (2026-11-11–):** visszatérés a saját apphoz. A jelenlegi induló pont egy minimális natív ablak írható szövegmezővel.

A régi kódverziókhoz a Git-előzményekben lehet visszanyúlni; a jelenlegi munkafa a kis egui alkalmazásra összpontosít.
