# D — műszaki állapot

A jelenlegi próba Flutter/Dart alapú app. A repóban a `src/main.dart` van. A Flutter-projekt váza az `app/` mappában jön létre (`.gitignore`-ban), a `scripts/deploy.sh` hozza létre, ha hiányzik, és release buildet készít `dist/`-be. A képernyő Material 3 témát használ.

Navigáció: `AppShell` — széles ablakban (≥700 px) bal oldali `NavigationRail`, keskeny nézetben alsó `NavigationBar`. Lapok: Napló (a meglévő `DiaryPage`), Feladatok és Beállítások (egyelőre placeholder, `_PlaceholderPage`). A lapok listája a `_tabs` konstansban van, új lap ott és a `_pageFor` switch-ben vehető fel.

`flutter analyze` és `flutter build linux --debug` sikeres. A fejlesztői környezetnek nincs elérhető grafikus kijelzője, ezért itt a natív ablakot nem lehetett megnyitni.

Még nincs mentés, bejegyzéslista, keresés vagy más platformos build. A mostani cél a Flutter UI és a projekt felépítésének kipróbálása.
