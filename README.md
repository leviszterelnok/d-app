# D

A D egy személyes napló app kísérlete. Ez a Flutter-próba egyetlen képernyő: teljes képernyőn nyíló ablak, sötét Material 3 kinézet, sorszámozott gépelhető naplómező, aktív sor kiemelése és gépelés közben automatikus görgetés. A beírt szöveg bezáráskor még elveszik.

## Futtatás és build

Szükséges a Flutter SDK. A repó az appkódot tartalmazza (`src/main.dart`). A Flutter-projekt váza az `app/` mappában jön létre, ez nincs a Gitben.

Futtatás (első alkalommal létrehozza az `app/` mappát):

```sh
scripts/deploy.sh linux
```

Csak futtatás fejlesztés közben:

```sh
cd app && flutter run -d linux -t ../src/main.dart
```

Release build: `scripts/deploy.sh linux` vagy `scripts/deploy.sh android`. Az eredmény a `dist/` mappában van.

A korábbi `build.sh` és a `dart/` mappa a Git-előzményekben megvan (eltávolítva a `dadfa00` commitban).

A repóban van a `d_app/` mappa is: ez az alapértelmezett `flutter create` váz (platform-mappák, `lib/main.dart`). A `scripts/deploy.sh` nem ezt építi, a futtatott kód a `src/main.dart`.

## Projekt története

- **Flutter (2026-11-08, `a19a865`–`96c379e`):** Androidra és Linuxra készült, Google Drive-központú személyes munkaterület.
- **Tauri 2 + TypeScript (2026-11-09–10, `41eb6c6`–`e1a2196`):** saját napló app CodeMirror szerkesztővel és Rust backenddel. Sok funkció bekerült, de a teljes platformos buildet nem ellenőriztük.
- **Obsidian-bővítmény (2026-11-10, `86b382a`–`479db2a`):** a saját app helyett Obsidianra épülő plugin lett a terv. A plugin-váz nem készült el; ez az irányváltás nem vált be.
- **Rust + egui (2026-11-11, `3093d76`–`1165e58`):** minimális írható ablak készült és lefordult.
- **Vite + TypeScript (2026-11-11, munkafa-próba):** böngészős változat volt; az app-szerűség és a fejlesztési rétegek nem tetszettek, ezért lecseréltük.
- **Flutter (2026-11-11, jelenlegi próba):** kis, natív asztali app alapját vizsgáljuk.
- **`d_app/` Flutter-váz (2026-11-12, `1394819`):** alapértelmezett Flutter-projekt került a repóba; a build nem használja.
- **Lapok és navigáció (2026-11-11):** a Flutter próbába `AppShell` került: oldalsó sín széles, alsó sáv keskeny nézetben, a Napló mellett Feladatok és Beállítások placeholder lapokkal. Később visszavontuk: a kezdőképernyő most csak a naplómező, feliratok nélkül (a korábbi commitok a történetben vannak).

A korábbi kódok és irányváltások commitjai a Git-előzményekben maradtak.
