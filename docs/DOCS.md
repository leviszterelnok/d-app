# D — műszaki állapot

A jelenlegi próba Flutter/Dart alapú app. A repóban a `src/main.dart` van. A Flutter-projekt váza az `app/` mappában jön létre (`.gitignore`-ban), a `scripts/deploy.sh` hozza létre, ha hiányzik, és release buildet készít `dist/`-be. A képernyő Material 3 témát használ.

Az app indításkor teljes képernyőre vált (`window_manager`, `setFullScreen(true)`). Jelenleg a `DiaryPage` az egyetlen képernyő, navigáció és feliratok nélkül. A naplómező legfeljebb 960 px széles, középre igazított, kerekített panel: bal oldalon sorszámsáv (64 px), az aktív sor háttérrel és világosabb sorszámmal jelölve. Gépelés közben a kurzor automatikusan látható marad. Cél: ne a képernyő szélén írj. Minimalista marad: nincs dátum, cím vagy súgó a képernyőn.

`flutter analyze` és `flutter build linux --debug` sikeres. A fejlesztői környezetnek nincs elérhető grafikus kijelzője, ezért itt a natív ablakot nem lehetett megnyitni.

Még nincs mentés, bejegyzéslista, keresés vagy más platformos build. A mostani cél a Flutter UI és a projekt felépítésének kipróbálása.

A `d_app/` mappa a `flutter create` alapértelmezett váza (platform-mappák, `lib/main.dart`). A `scripts/deploy.sh` ezt nem használja; a futtatott kód a `src/main.dart`. Hogy a `d_app/` a repóban maradjon-e, azt a felhasználó dönti el.
