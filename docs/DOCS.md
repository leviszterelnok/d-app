# D — műszaki állapot

A D egy billentyűzetes, vim-szerű szövegszerkesztő Flutterben (Linux asztal). A kód a `d_app/` mappában van.

## Fájlok

| Fájl | Tartalom |
|---|---|
| `d_app/lib/main.dart` | Belépési pont, `MyApp` indítása. |
| `d_app/lib/app.dart` | `MaterialApp`, sötét téma (`blueGrey`), a főképernyő a `VimEditor`. `debugShowCheckedModeBanner: true`. |
| `d_app/lib/config.dart` | Beállítások: `kPanelName` (a panel neve, alapból `QTask`), `kPanelBaseRows` (alap sorszám, 5), `kPanelBelow` (fókuszban a kijelöléstől lefelé látszó elemek száma, 4). |
| `d_app/lib/vim_editor.dart` | A teljes szerkesztő: állapot, billentyűkezelés, megjelenítés, QTask panel, értesítések. Körülbelül 1000 sor. |
| `d_app/test/widget_test.dart` | Smoke teszt: a `MyApp` a `VimEditor`-t mutatja. |

Platform-mappák: `android`, `ios`, `linux`, `macos`, `web`, `windows`. Függőségek: `google_fonts`, `cupertino_icons`.

## Állapot a kódban


**Módok**
- `_mode`: `normal`, `insert`, `visual`.
- `_mqInput` + `_mqBuf` + `_mqPos`: INPUT mód (beírt szöveg, kurzorpozíció).
- `_mwOpen` (panel látszik), `_mwFocus` (a fókusz a panelen van), `_mwSel` (kijelölt elem).

**QTask panel**
- `_mq`: `_MqItem` lista (név, alap szöveg). Az új elem a lista végére kerül; a panel a legfrissebbet mutatja felül.
- Azonos nevű elem cseréli a régit.
- Megjelenítés (`_buildMw`): sorszám, név (fehér, félkövér), alap szöveg (szürke). Kijelölve: zöld blokk, fehér szöveg, lekerekített sarkok.
- Méret: fókuszban a kijelöléstől lefelé `kPanelBelow` elem látszik, a növekedés a lista végén megáll. Fókusz nélkül `kPanelBaseRows` (5) sor.
- Üres állapot: középen „Nincsen még QTask”.
- A panel a jobb alsó sarokban lebeg a szerkesztő fölött, a szerkesztő szélessége nem változik.
- Tördelés: a panel alá eső sorok (az alap 5 soros rész alatt) a panel bal széléig törnek (`_narrowRows`, `_updateNarrowRows`). A panel felfelé növesztett része nem befolyásolja a tördelést.

**Értesítések**
- `_notes`, jobb felső sarok, 1,5 másodperc után törlődnek.

**Görgetés**
- `_rowKeys`: soronkénti kulcs. A `_ensureVisible` a kurzortól 5 sorra fel és le is görget (vim `scrolloff=5`).

## Billentyűk

**Normál mód**
- Mozgás: `h j k l`, nyilak, `0`, `$`, `_`, `w`, `b`, `G`; darabszám elé (`10j`).
- Szerkesztés: `x`, `dd`, `yy`, `p`, `P`, `o`, `O`, `i`, `a`, `A`, `I`.
- `v`: vizuális (sor) kijelölés, `j`/`k`, `y`, `d`, `v` vagy `Esc` kilép.
- `yy`, `dd`, vizuálisban `y`/`d`: csak a belső regiszterbe kerül. `p` / `P`: a belső regiszter.
- Rendszer vágólap (`cv`): normálban `c` után `v` a vágólap beillesztése a sor alá. Vizuálban `c` a kijelölést másolja a rendszer vágólapra, és értesítést mutat.
- `Ctrl+C` vizuálisban: ugyanaz, mint a vizuális `c`. `Ctrl+V`: a vágólap beillesztése (normál: a sor alá, insert: a kurzornál, vizuál: a kijelölés helyére). Más módban a Ctrl+C a munkaterületé.
- Jobb klikk: helyi menü, „Másolás” (csak vizuálisban aktív) és „Beillesztés”.
- Egér: kattintás a sorra (a kurzor a kattintott karakterre áll), húzás a sorok között vizuális kijelölés (a lenyomás sora a horgony). Kattintás vizuálisban kilép belőle. Húzás a szerkesztő szélén kívülre nem görget.
- `mq`: INPUT mód, lásd lent.
- `mw`: a QTask panel. Ha zárva van, megnyitja és fókuszba viszi; ha nyitva van, de a szövegben vagy, a fókuszt a panelre viszi; ha a panelen vagy, bezárja.

**INPUT mód (`mq`)**
- Formátum: `Név: alap szöveg`. A név kötelező, az alap szöveg nem.
- A beírt szöveg a jelenlegi karakter után kezdődik, erős kék háttéren (halvány kék, `0xFF1E3A8A`).
- A kurzor üres mezőnél kék, gépelés közben fehér.
- Bal/jobb nyilak: mozgás a beírt szövegben. Backspace: törlés a kurzor előtt.
- `Enter`: mentés a QTask panelbe. `Esc`: elvetés.

**VIEW mód (QTask panel fókuszban)**
- `j` / `k` vagy nyilak: kijelölés le-fel.
- `d`: a kijelölt elem törlése.
- `Esc`: fókusz vissza a szövegre; a panel nyitva marad.
- `m` `w`: bezárja a panelt.

**Státuszsor**
- Bal: mód (`NORMAL`, `INSERT`, `VISUAL`, `INPUT`, `VIEW`), mellette a parancssor (`:` után a beírt szöveg) vagy a hiba. Jobb: függő parancs, és a panel neve (`kPanelName`).

**Parancssor (`:`)**
- `:w` mentést indít. `:q`, `:qa`, `:wq`, `:wqa` ugyanazt teszi: mentés után kilép (a mentés automatikus, ezért a `w`-s változatok is csak kilépnek). Kis- és nagybetű nem számít (`WQA` is kilép).
- Hibás parancs: piros „Nincs ilyen parancs: :xyz” a státuszsor bal oldalán, nincs értesítés. Új parancs (`:`) kezdésekor a hiba törlődik. Üres parancs nem csinál semmit.
- `:wa` (megszokásból gyakran beírt hibás parancs): csak egy számot ír ki, ahányszor eddig beírtam. A szám a Drive-on, `appdata/wa.bin`-ben van (`kWaPath`, szövegként). Ha a betöltése nem sikerült, nem írja felül, és sima hibát mutat.

## Asztali munkaterület (lapok)

A `d_app/lib/desktop_workspace.dart` kezeli (asztalon; mobilon nem fut).

Fogalmak:
- **Lap**: egy nézet (napló, beállítások). Ikonja van, a tabsávon ikonként látszik. A Napló egyszerre egyszer nyitható.
- **Csoport**: lapok gyűjteménye, saját ablak-elrendezéssel. Üres csoport nincs: az utolsó lap bezárásakor megszűnik. Számot nem mutat, csak Alt+szám tartozik hozzá.
- **Ablak**: a csoport egy része, egy lapot mutat. Egyelőre csak jobbra osztás van.
- **Tabsáv** (felül): csoportonként egy sáv a lapikonokkal; az aktuális csoport sávja világosabb. Középen az aktuális lap neve. Ha a bal oldali elemek elérnék a feliratot, a többi a felirat után folytatódik.
- **Vim-sáv** (alul): globális, ha van nyitott napló.

Billentyűk:
- `Ctrl+Shift+P`: új lap. `Enter` jobbra nyit, `o` az aktuális ablakban, `Esc` bezár.
- `Ctrl+W` + `h/j/k/l`: ablakok közötti mozgás a csoporton belül.
- `Alt+1…9`: ugrás egy létező csoportra.
- `Alt+Shift+1…9`: az aktuális lap átvitele a csoportba (ha nincs, létrejön).
- `Alt+c`: az aktuális lap bezárása.
- Beállítások: fiók újrakötése, PIN változtatása.

Kiemelés: egységesen a `kAccent` (zöld, `config.dart`) minden kijelöléshez. Kivétel a beviteli (INPUT) mód kék színei.

A szerkesztő a Ctrl- és Alt-kombinációkat továbbengedi a munkaterületnek.

## Blokkok (szekciók)

- A teljes fájl egy top-level blokk. Minden sornak van szintje (a blokk mélysége), ez adja a behúzást: `szint × 12 px`. Nincs `{}`.
- Fejléc (szekció): a sor neve. A fejléc a szülő blokkban áll, a tartalma alatta, eggyel beljebb lévő sorok, amíg szint nem kisebb.
- Létrehozás: normál módban `ms` a soron (a sor szövege lesz a név, a kurzor az új tartalmi sorba kerül); mq-panelben `Enter` (az elem neve lesz a szekció, az alap szöveg a tartalma, az elem törlődik a listából); visual módban `m` `s`: a képernyő közepén név kérése, a kijelölt sorok (mozgatva) az új szekció tartalma.
- Megjelenítés: a fejléc sora végén `{`, a blokk utolsó sora alatt a fejléc szintjén `}`. A `{` és `}` csak megjelenítés, a fájlban nincs.
- Navigáció normálban: `j`/`k` és a nyilak egyesével végigmennek a sorokon és a `}`-ken. Insert módban a nyilak a saját blokkon belül maradnak, a `}`-re nem lépnek.
- A `}`-n: `j`/`k` lép tovább, `o` új sort nyit a blokk után, a blokk szintjén. Más billentyű ott nem csinál semmit.
- `J`/`K`: a sor (és a mélyebb sorai) a testvére fölé/alá kerül.
- Jobb klikk (desktop) és hosszú nyomás (mobil): felugró lista Másolás, Kivágás, Beillesztés, Szekció elemekkel. Desktopon vizuálban a kijelölésre, egyébként az aktuális sorra hat. Mobilon az első hosszú nyomás a horgony, a következő a tartomány másik vége; a „Kijelölés törlése” elem törli. Új művelet a listához egy új elem a kódban (`_menuItems` desktopon, `_menuActions` mobilon).
- `i` sorra: abban a blokkban szerkeszt. `i` fejlécen: a név szerkesztése.
- `g` fejlécen: insert módba a szekció saját blokkjának első sorába.
- Enter: a blokk tartománya bővül (ugyanaz a szint; fejléc után a tartalom első sora).
- Fejléc törlése (`dd`, vagy Esc üres nevű fejlécen): a tartalma a fölötte lévő blokkhoz csatlakozik (szintje eggyel csökken).
- Fejléc elején Backspace: csak üres sor fölé mozog (az üres sor eltűnik), szöveges sor fölé nem olvad bele.
- Mentés: a napló v7 formátumban, sorokként szöveg, `s` (fejléc) és `l` (szint) mezőkkel.

## Build és futtatás

```sh
cd d_app
flutter run -d linux
```

## Ismert hiányosságok

- Mentés, fájlkezelés, napló- és feladatfunkció nincs.
- Mobilon (Android/iOS) soronkénti szerkesztő fut (`mobile_editor.dart`), ugyanazokat a Drive-fájlokat használja, mint asztalon (`storage_paths.dart`). Ugyanaz a szekciófa: sorszintenkénti behúzás, fejlécek félkövéren, a „Szekció” gomb és a hosszú nyomással jelölt sorok szekcióba mozgatása. Nincs nyitás/zárás. A mobil mentés a háttérbe kerüléskor azonnal fut. Nem lett lefordítva/tesztelve, a felhasználó teszteli.
- A kódot ebben a munkakörnyezetben nem tudtuk lefordítani (nincs Flutter SDK), a működést a felhasználó tesztelte.
- Egy másik gépen (asztali Linux) a fekete ablakos hiba fennállt egy korábbi állapotban; a laptopon működött. Az ok nincs tisztázva.
- Egy QTask-sor hosszú szövege elipszissel csonkolódik (nincs többsoros tördelés a panelben).
- A szerkesztő betűtípusa arányos (Inter), a kódblokk monospace (JetBrains Mono).
- A `test/widget_test.dart` az aktuális appot ellenőrzi, de a szerkesztő `google_fonts`-ot használ, ami futtatáskor hálózatot kérhet.
