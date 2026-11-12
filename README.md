# D

A D egy személyes napló-, jegyzet- és feladatrendszer. Jelenleg a Flutter-projekt váza készül: a `d_app/` mappában egy alapértelmezett Flutter-app van („Hello, World”), naplófunkció még nincs benne.

## Repó felépítése

```
d_app/      Flutter-projekt (az aktuális app)
docs/       műszaki és felhasználói dokumentáció
AGENTS.md   együttműködési szabályok
README.md   ez a fájl
```

## Futtatás

Szükséges a Flutter SDK.

```sh
cd d_app
flutter run -d linux
```

## Projekt története

A commit-történet teljes egészében megvan. A korábbi Flutter-prototípus (napló-szerkesztő, sorszámozás, teljes képernyő) a `src/main.dart`-ban volt, ezt a `8450c65` commit tartalmazza; visszanézhető a `git show 8450c65:src/main.dart` paranccsal.

- **Flutter (2026-11-08, `a19a865`–`96c379e`):** Androidra és Linuxra készült, Google Drive-központú személyes munkaterület.
- **Tauri 2 + TypeScript (2026-11-09–10, `41eb6c6`–`e1a2196`):** saját napló app CodeMirror szerkesztővel és Rust backenddel. Sok funkció bekerült, de a teljes platformos buildet nem ellenőriztük.
- **Obsidian-bővítmény (2026-11-10, `86b382a`–`479db2a`):** a saját app helyett Obsidianra épülő plugin lett a terv. A plugin-váz nem készült el; ez az irányváltás nem vált be.
- **Rust + egui (2026-11-11, `3093d76`–`1165e58`):** minimális írható ablak készült és lefordult.
- **Vite + TypeScript (2026-11-11, munkafa-próba):** böngészős változat volt; az app-szerűség és a fejlesztési rétegek nem tetszettek, ezért lecseréltük.
- **Flutter prototípus (2026-11-11, `e962aa9`–`8450c65`):** kis, natív asztali napló-szerkesztő `src/main.dart`-ban, `scripts/deploy.sh` buildszkripttel. Ezt később eltávolítottuk a repóból.
- **Lapok és navigáció (2026-11-11):** a Flutter prototípusba `AppShell` került: oldalsó sín széles, alsó sáv keskeny nézetben, a Napló mellett Feladatok és Beállítások placeholder lapokkal. Később visszavontuk: a kezdőképernyő csak a naplómező lett, feliratok nélkül.
- **`d_app/` Flutter-projekt (2026-11-12, `1394819`):** alapértelmezett `flutter create` váz; ez lett az aktuális projekt.

A korábbi kódok és irányváltások commitjai a Git-előzményekben maradtak.
