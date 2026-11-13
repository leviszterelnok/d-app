# D — mit tud most?

A D jelenleg egy billentyűzetes, vim-szerű szövegszerkesztő. Asztali gépen használható; mobilon még nincs külön változat.

## Most használható

- Indítás: `cd d_app && flutter run -d linux`.
- Mozgás: `h j k l`, nyilak, `0`, `$`, `_`, `w`, `b`, `G`; darabszám elé (pl. `10j`).
- Szerkesztés: `i a A I o O` beszúrás, `Esc` normál mód; `x`, `dd`, `yy`, `p`, `P`; `v` kijelölés (`j`/`k`, `y`, `d`).
- Szekció: `ms` a sort szekcióvá teszi (a szöveg a neve), a kurzor egy sorral lejjebb ugrik. A szekció nagyobb, félkövér. Ha a sor kiürül, a szekció megszűnik.
- Kódblokk: `mc`.
- mq: `mq` után írd be: `Szekciónév: alap szöveg` (az alap szöveg nem kötelező, a név igen). `Enter` menti, `Esc` elveti. Ha ugyanilyen nevű vázlat már van, lecseréli.
- Ha szekció jön létre a vázlat nevével, a vázlat törlődik, az alap szövege a szekció alá kerül.
- mw (asztal): `mw` megnyitja a vázlatlistát a jobb alsó sarokban; ha nyitva van, de nem ott jársz, odaugrik; újra `mw` bezárja. `j`/`k` mozgás, `d` törlés, `Enter` beszúrás szekcióként, `Esc` vissza a szövegbe (az ablak marad).
- Értesítések a bal felső sarokban, 1,5 másodpercig.

## Ami még nincs benne

- Napló, jegyzet vagy feladat rögzítése.
- Mentés, keresés vagy eszközök közötti szinkronizálás.

Ez egy technológiai próba: azt nézzük meg, milyen érzés Flutterben építeni a D-t.
