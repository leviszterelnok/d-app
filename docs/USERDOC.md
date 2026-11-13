# D — mit tud most?

A D egy billentyűzetes, vim-szerű szövegszerkesztő. Asztali gépen (Linux) használható; mobilon még nincs külön változat.

## Indítás

```
cd d_app
flutter run -d linux
```

## Mozgás

- `h j k l` vagy nyilak.
- `0` sor eleje, `$` sor vége, `_` első nem üres karakter.
- `w` / `b` szó előre / vissza.
- `G` utolsó sor, `5G` az 5. sor.
- Darabszám elé írva: `10j`, `3l`.
- A kurzortól 5 sorra mindig látszik a szöveg.

## Szerkesztés

- `i`, `a`, `A`, `I`: beszúrás. `Esc`: vissza normál módba.
- `o` / `O`: új sor a kurzor alá / fölé.
- `x`: karakter törlése.
- `dd`: sor törlése. `yy`: sor másolása. `p` / `P`: beillesztés alá / fölé.
- `v`: kijelölés. `j` / `k` a kijelölés bővítése, `y` másol, `d` töröl, `Esc` kilép.

## Szekció (`ms`)

- Az `ms` a jelenlegi sor szövegét szekcióvá teszi: nagyobb, félkövér sor lesz.
- Ha a fölötte lévő sor nem üres, a szekció elé üres sor kerül.
- A kurzor a szekció alatti sorba ugrik. Ha nincs ott sor, létrejön egy.
- Ha a sor kiürül, a szekció megszűnik.

## Kódblokk (`mc`)

Egy üres kódblokk jön létre (három backtick közé).

## QTask: vázlatok (`mq`, `mw`)

**`mq` (új vázlat)**
- Egy beviteli mód nyílik, a státuszsorban `INPUT`.
- Formátum: `Szekciónév: alap szöveg`. A szekciónév kötelező, az alap szöveg nem.
- `Enter`: mentés. `Esc`: elvetés.
- Ha már van ugyanilyen nevű vázlat, az új lecseréli.
- Bal/jobb nyilakkal lehet mozogni a beírt szövegben, a `Backspace` a kurzor előtti karaktert törli.

**`mw` (a QTask panel)**
- Először nyitja meg a panelt a jobb alsó sarokban, és a fókusz oda kerül.
- Ha a panel nyitva van, de a szövegben vagy, `mw` a fókuszt a panelre viszi. Ha a panelen vagy, a `mw` bezárja.
- Alapból 5 sor látszik, a többi elem a lista végéig fókuszban növeli a panelt.
- `j` / `k` vagy nyilak: kijelölés le-fel.
- `d`: a kijelölt elem törlése.
- `Enter`: a kijelölt elem beszúrása szekcióként a szövegbe.
- `Esc`: vissza a szövegre, a panel marad nyitva.
- Sorszám van minden elem előtt. Üres panelben „Nincsen még QTask” áll.

A panel neve (`QTask`) a `d_app/lib/config.dart` fájlban állítható.

## Értesítések

A jobb felső sarokban jelennek meg, 1,5 másodpercig. Például: „QTask mentve: …”, „QTask törölve”.

## Ami még nincs benne

- Napló, jegyzet vagy feladat mentése.
- Fájl megnyitása, mentése.
- Mobilos változat.
