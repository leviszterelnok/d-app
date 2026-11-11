# D

A D egy személyes napló app kísérlete. Ez a Flutter-próba egyetlen képernyő: megnyitható ablak, dátum, Material 3 kinézet és gépelhető naplómező. A beírt szöveg bezáráskor még elveszik.

## Futtatás és build

Szükséges a Flutter SDK. A Linuxos futtatáshoz Linux desktop build eszközök is kellenek.

```sh
./build.sh run
```

Linuxos release build:

```sh
./build.sh
```

Androidos release APK:

```sh
./build.sh android
```

A build kimenetei a gyökér `build/` könyvtárába kerülnek. Az Android platformfájlokat a script első Android buildnél hozza létre a `dart/` alatt.

A fő appkód a gyökér `src/main.dart` fájljában van. A Flutter projekt és a Linuxos C++ runner a `dart/` alatt található; ezt az első UI-próbánál nem kell módosítani.

## Projekt története

- **Flutter (2026-11-08, `a19a865`–`96c379e`):** Androidra és Linuxra készült, Google Drive-központú személyes munkaterület.
- **Tauri 2 + TypeScript (2026-11-09–10, `41eb6c6`–`e1a2196`):** saját napló app CodeMirror szerkesztővel és Rust backenddel. Sok funkció bekerült, de a teljes platformos buildet nem ellenőriztük.
- **Obsidian-bővítmény (2026-11-10, `86b382a`–`479db2a`):** a saját app helyett Obsidianra épülő plugin lett a terv. A plugin-váz nem készült el; ez az irányváltás nem vált be.
- **Rust + egui (2026-11-11, `3093d76`–`1165e58`):** minimális írható ablak készült és lefordult.
- **Vite + TypeScript (2026-11-11, munkafa-próba):** böngészős változat volt; az app-szerűség és a fejlesztési rétegek nem tetszettek, ezért lecseréltük.
- **Flutter (2026-11-11, jelenlegi próba):** kis, natív asztali app alapját vizsgáljuk.
- **Lapok és navigáció (2026-11-11):** a Flutter próbába `AppShell` került: oldalsó sín széles, alsó sáv keskeny nézetben, a Napló mellett Feladatok és Beállítások placeholder lapokkal.

A korábbi kódok és irányváltások commitjai a Git-előzményekben maradtak.
