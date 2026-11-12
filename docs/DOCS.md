# D — műszaki állapot

Az aktuális projekt a `d_app/` mappában van: egy Flutter-projekt, a `flutter create` alapértelmezett vázán.

- `d_app/lib/main.dart`: egy `MyApp` widget, ami „Hello, World” szöveget mutat egy `Scaffold`-ban.
- `d_app/pubspec.yaml`: név `d_app`, Flutter SDK, `cupertino_icons`, `flutter_lints`.
- Platform-mappák: `android`, `ios`, `linux`, `macos`, `web`, `windows`.

Naplófunkció, mentés, navigáció vagy platformspecifikus logika még nincs. A korábbi Flutter-prototípus (napló-szerkesztő, `window_manager`) a `src/main.dart`-ban volt, a `8450c65` commitban látható; később eltávolítottuk.

Build és futtatás:

```sh
cd d_app
flutter run -d linux
```

Ezt az állapotot itt nem tudtam Flutterrel ellenőrizni (a környezetben nincs Flutter SDK), ezért `flutter analyze` és build eredménye nincs megerősítve.
