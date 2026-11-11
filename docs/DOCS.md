# D — műszaki állapot

## Jelenlegi irány (2026-11-11)

Saját natív alkalmazás Rustban, az `egui` GUI-könyvtárral és az `eframe` alkalmazáskerettel. Ez lehetővé teszi, hogy a GUI és az app logikája is Rustban maradjon, és fokozatosan épüljön. A jelenlegi szövegmező egyszerű `String`; szerkesztőfunkciókat még nem implementálunk saját kézzel.

## Elkészült

- Cargo-projekt és natív `eframe` belépési pont.
- Ablak címmel, minimális mérettel, címsorral és gépelhető többsoros mezővel.
- A program `cargo run` paranccsal indítható.

Fordítás ellenőrzése: `cargo check` sikeres (2026-11-11). Az `eframe` 0.37 `App` traitje az `update` helyett `ui(&mut self, ui, frame)` metódust vár.

## Még hiányzik

- Mentés és visszatöltés: most a szöveg bezáráskor elveszik.
- Naplóbejegyzések, fájlformátum, keresés, témák, gyorsbillentyűk.
- Más operációs rendszerekre és mobilra szánt build-folyamat.

## Irányváltások

A korábbi Flutter, Tauri és Obsidian korszakokat, valamint azok commit azonosítóit a gyökér `README.md` története foglalja össze. A Git-előzmények megmaradtak.
