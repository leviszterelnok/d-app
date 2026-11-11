# D — műszaki állapot

A jelenlegi próba Flutter/Dart alapú app. A repóban a `src/main.dart` van. A Flutter-projekt váza az `app/` mappában jön létre (`.gitignore`-ban), a `scripts/deploy.sh` hozza létre, ha hiányzik, és release buildet készít `dist/`-be. A képernyő Material 3 témát használ.

Jelenleg a `DiaryPage` az egyetlen képernyő, navigáció és feliratok nélkül. Egy szövegmező van középen, az ablak szélességének felében, kerekített, felületszínű panelben. Cél: ne a képernyő szélén írj. Minimalista marad, nincs dátum, cím vagy súgó.

`flutter analyze` és `flutter build linux --debug` sikeres. A fejlesztői környezetnek nincs elérhető grafikus kijelzője, ezért itt a natív ablakot nem lehetett megnyitni.

Még nincs mentés, bejegyzéslista, keresés vagy más platformos build. A mostani cél a Flutter UI és a projekt felépítésének kipróbálása.
