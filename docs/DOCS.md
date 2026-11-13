# D — műszaki állapot

Az app a `d_app/` mappában van: egy Flutter-projekt, billentyűzetes, vim-szerű szövegszerkesztővel.

- `d_app/lib/main.dart`: belépési pont, `MyApp` indítása.
- `d_app/lib/app.dart`: `MaterialApp`, sötét téma; a főképernyő a `VimEditor`.
- `d_app/lib/vim_editor.dart`: a szerkesztő: állapot, billentyűkezelés, megjelenítés, mq/mw, értesítések.
- `d_app/lib/line_render.dart`: ideiglenesen kikapcsolva. A teljes tartalma (színek, régi `<section>` sorelemző) kommentben van, nincs importálva.
- `d_app/pubspec.yaml`: név `d_app`, Flutter SDK, `cupertino_icons`, `flutter_lints`.
- Platform-mappák: `android`, `ios`, `linux`, `macos`, `web`, `windows`.

## Állapot a kódban

- Sorok: `_lines` (szöveg) és `_sec` (szekció-jelölő) párhuzamos lista. A szekció nincs a szövegben. Üres sorból a jelölés megszűnik (`_syncSections`).
- Sorműveletek csak `_insertLine` / `_removeLines` segédeken át, hogy a két lista hossza egyezzen. Yank/paste a jelölést is viszi (`_regSec`).
- mq: `_mq` (`_MqItem`: név, alap szöveg), a legrégebbi van elöl; az mw a legfrissebbet mutatja felül. Azonos név cseréli a régit.
- mq beviteli mód: `_mqInput`, `_mqBuf`. A bevitt szöveg a kurzornál, kékes háttérrel jelenik meg, nem kerül a sorokba.
- mw: `_mwOpen` (látszik), `_mwFocus` (a kurzor benne van; ilyenkor a szöveg kurzora rejtve), `_mwSel` (kijelölés a megjelenítési sorrendben).
- A szerkesztő jobb széle mw nyitva 276 px-szel szűkebb, hogy a szöveg ne menjen az ablak alá.
- Értesítések: `_notes`, 1.5 mp után törlődnek.
- Színek: `line_render.dart` és a `vim_editor.dart` színes részei kommentben, nincs használva.

A régi Flutter-prototípus (`window_manager`) a `8450c65` commitban látható, később eltávolítottuk.

Build és futtatás:

```sh
cd d_app
flutter run -d linux
```

## Nincs még / ismert

- Mentés, fájlkezelés, napló- és feladatfunkció.
- Mobil: a kód jelenleg mobilon is a vim-parancsokat használja. Terv: mobilon sima szövegszerkesztő, vim-parancsok nélkül (még nincs megvalósítva).
- Nem fordítottam és nem futtattam (a környezetben nincs Flutter SDK), `flutter analyze` nincs megerősítve.
- `d_app/test/widget_test.dart` még a régi számláló-tesztet tartalmazza, a jelenlegi appra nem illik.
