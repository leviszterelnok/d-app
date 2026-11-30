# D — műszaki állapot

A D egy billentyűzetes, vim-szerű szövegszerkesztő Flutterben (Linux asztal). A kód a `d_app/` mappában van.

## Fájlok

| Fájl | Tartalom |
|---|---|
| `d_app/lib/main.dart` | Belépési pont, `MyApp` indítása. |
| `d_app/lib/app.dart` | `MaterialApp`, sötét téma (`blueGrey`), a főképernyő a `VimEditor`. `debugShowCheckedModeBanner: true`. |
| `d_app/lib/config.dart` | Beállítások: `kPanelName` (a panel neve, alapból `QTask`), `kPanelBaseRows` (alap sorszám, 5), `kPanelBelow` (fókuszban a kijelöléstől lefelé látszó elemek száma, 4). |
| `d_app/lib/vim_editor.dart` | A teljes szerkesztő: állapot, billentyűkezelés, megjelenítés, QTask panel, értesítések. Körülbelül 1000 sor. |
| `d_app/lib/line_render.dart` | Ideiglenesen kikapcsolva. A teljes tartalma (színek, `<section>` sorelemző) kommentben van, nincs importálva. |
| `d_app/test/widget_test.dart` | Smoke teszt: a `MyApp` a `VimEditor`-t mutatja. |

Platform-mappák: `android`, `ios`, `linux`, `macos`, `web`, `windows`. Függőségek: `google_fonts`, `cupertino_icons`.

## Állapot a kódban

**Sorok és szekciók**
- `_lines` (szöveg) és `_sec` (szekció-jelölő) párhuzamos lista. A szekció nincs a szövegben.
- Sor-műveletek csak `_insertLine` / `_removeLines` segédeken át, hogy a két lista hossza egyezzen.
- Yank és paste a szekció-jelölést is viszi (`_register`, `_regSec`).
- `_syncSections`: üres sorból a szekció megszűnik.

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
- `yy`, `dd`, vizuálisban `y`/`d`: csak a belső regiszterbe kerül (megőrzi a szekció-jelölőt). `p` / `P`: a belső regiszter.
- Rendszer vágólap (`cv`): normálban `c` után `v` a vágólap beillesztése a sor alá. Vizuálban `c` a kijelölést másolja a rendszer vágólapra, és értesítést mutat.
- `Ctrl+C` vizuálisban: ugyanaz, mint a vizuális `c`. `Ctrl+V`: a vágólap beillesztése (normál: a sor alá, insert: a kurzornál, vizuál: a kijelölés helyére). Más módban a Ctrl+C a munkaterületé.
- Jobb klikk: helyi menü, „Másolás” (csak vizuálisban aktív) és „Beillesztés”.
- Egér: kattintás a sorra (a kurzor a kattintott karakterre áll), húzás a sorok között vizuális kijelölés (a lenyomás sora a horgony). Kattintás vizuálisban kilép belőle. Húzás a szerkesztő szélén kívülre nem görget.
- `ms`: a sor szövege lesz a szekció neve. Ha a fölötte lévő sor nem üres, a szekció elé üres sor kerül. A kurzor a szekció alatti sorba ugrik (ha nincs, létrejön). Ha van azonos nevű QTask elem, az alap szövege a szekció alá kerül, a kurzor annak a végére.
- `mc`: kódblokk (` ``` ` sorok közé).
- `mq`: INPUT mód, lásd lent.
- `mw`: a QTask panel. Ha zárva van, megnyitja és fókuszba viszi; ha nyitva van, de a szövegben vagy, a fókuszt a panelre viszi; ha a panelen vagy, bezárja.

**INPUT mód (`mq`)**
- Formátum: `Szekciónév: alap szöveg`. A név kötelező, az alap szöveg nem.
- A beírt szöveg a jelenlegi karakter után kezdődik, erős kék háttéren (halvány kék, `0xFF1E3A8A`).
- A kurzor üres mezőnél kék, gépelés közben fehér.
- Bal/jobb nyilak: mozgás a beírt szövegben. Backspace: törlés a kurzor előtt.
- `Enter`: mentés a QTask panelbe. `Esc`: elvetés.
- Üres mezőnél nem menthető, a név üres marad: értesítés „Szekció név kötelező”.

**VIEW mód (QTask panel fókuszban)**
- `j` / `k` vagy nyilak: kijelölés le-fel.
- `d`: a kijelölt elem törlése.
- `Enter`: a kijelölt elem beszúrása szekcióként a kurzor sorába (ha az üres) vagy a kurzor fölé (ha nem), az `ms` szabályai szerint.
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

## Mobil keret (`d_app/lib/mobile_shell.dart`)

- `MobileShell` fogja körbe a `MobileEditor`-t. A napló `IndexedStack`-ben él, lapváltáskor nem töltődik újra.
- Parancs menü: a képernyő felső sávjából indított lehúzás nyitja, a panel követi az ujjat (animálva nyílik / záródik). Elemei: Napló, Beállítások. Zárás: koppintás a háttérre, felfelé húzás a menün, vissza gomb, vagy egy elem választása.
- Beállítások lap: Fiók újrakötése, PIN változtatása (ugyanaz, mint asztalon). A menü itt is elérhető, a „Napló” visszavisz.
- Tétlenség: görgetéskor és íráskor megjelenik, 2 mp után eltűnik (Obsidian-szerűen) az alsó eszköztár és a bal felső oldalpanel-ikon (még nem csinál semmit, később a fájlok közti mozgás). A `MobileEditor` `active` értesítője (`ValueNotifier<bool>`) viszi a jelzést a keretnek. Az eszköztár a szöveg fölött lebeg (`Stack`), a QTask panel nyitásakor és a hozzáadó mező fókuszánál végig látszik.
- Kijelölés menü (`_buildContextMenu`): egyedi tálca a D stílusában. Kivágás, Másolás, Beillesztés mindig; kijelöléskor mellé Szekció és Define. A Szekció felugró ablakban kéri a nevet, és a kijelölt sorok elé szúr egy szekció-sort (fölötte üres sor, ha kell). A Define még csak értesítést mutat, a következő lépés.
## Megjelenés (mobil)

- Közös stílus: `d_app/lib/ui.dart`. Meleg, sötét felületek rétegekben (háttér, kártya, emelt elem: `surfaceContainer*`), finom világos keret és puha árnyék (`surfaceDecoration`, `softShadow`), nagy lekerekítés. A kiválasztott elem halvány kiemelés-színű csempe (`selectedTileDecoration`), nem teli zöld.
- Téma: `buildDarkScheme()` (`app.dart`). Beviteli mezők: `fieldDecoration`.
- Szín: előre megadott körök + szabad szín (szivárványos kör): telítettség/fényesség négyzet, árnyalat-sáv, hex mező (`showColorPickerDialog`).

## Define rendszer (mobil)

A define a főnaplóra mutató hivatkozás, nem másolat. A kód: `define_store.dart` (modell, mentés, fuzzy), `define_ui.dart` (felület), a beépítés a `mobile_editor.dart`-ban.

- **Jelölés:** a define egy rész (`DefinePart`) karakter-tartománya a naplóban: `[start, end)` (`DefRange`, a naplófájl `"ranges"` listájában). A szerkesztés közben a `shiftRanges` mozgatja a határokat: a tartományon belül írt szöveg bővíti, a kezdete elé vagy a vége mögé írt kívül marad. Régi, soronkénti (`"def"`) jelölést betöltéskor tartományra alakítja.
- **Nyilvántartás:** `appdata/napló/define.json` (`kDefinePath`): define-ok (path, lista-e, szín, részek) és a tagek. A szín define-onként, a tagek részenként vannak. A tagek globális készlete is itt van.
- **Létrehozás:** kijelölés, Define a menüben, lent felugró ablak: Path és név (`Projects/D_app/vmi`), szín (előre megadott + szabad árnyalat), tagek, Define gomb. A végi `/` listát jelent (`Projects/D_app/TODO/`). Ha a path már létezik, a gomb Hozzáadás: új rész kerül a meglévő define-hoz (a szín marad). Visszajelzés: értesítés a képernyő tetején.
- **Napló jelölése:** egysoros tartomány: aláhúzás a define színével. Többsoros: szaggatott vonal balra, a kezdő karakter fölött és a záró karakter alatt egy-egy pötty.
- **Tagek:** a hozzáadottak keretben, × ikonnal törölhetők. A „Tagek megadása” egy keresőmezőt nyit, alatta az összes tag fuzzy rangsorban (a legjobb találat elöl). Ha nincs ilyen tag, a mező melletti ikon létrehozza és hozzáadja. Egy sorban maradnak, a hosszúak levágva.
- **Oldalsáv:** a bal felső ikonnal nyílik. Fent a define-ok fája (mappák becsukhatók), alul a Napló gomb. Define hosszan nyomva: törlés (a napló szövege marad).
- **Define nézete:** felül szürkésebb sáv a névvel, a hellyel és a szín választóval; részenként szürke tagsáv, alatta a szerkeszthető szöveg. A szöveg a napló tartományára élő nézet: a szerkesztés a naplóba íródik vissza. Több rész között vastag elválasztó, a lista a legutolsó résznél nyílik. A név melletti nyíllal (részenként is) a naplóban az adott sorra ugrik.
- **Napló nélküli define:** az oldalsáv fejlécében a + gombbal; a rész saját szöveget kap (`DefinePart.text`, a `define.json`-ban). Az oldalsáv elemén hosszan nyomva: lista esetén Új elem hozzáadása (ugyanaz a lap, a path előtöltve), Törlés.
- **Parancs menü:** a képernyő felső sávjából (kb. 64 px a státuszsor alatt) indított lehúzás nyitja; a panel követi az ujjat, elengedéskor a sebesség vagy a távolság dönt, animálva nyílik / záródik.
- **Ismert hiányosságok:** nincs átnevezés és path-áthelyezés; az eszköztár (visszavonás) a define nézetében nem látszik, a szerkesztés mégis visszavonható a napló eszköztárával.
- Új lap felvétele: `_Page` enum + elem a `_buildPanel`-ben + elem az `IndexedStack`-ben.

## Munkamenetek és előzmények (`d_app/lib/history.dart`)

- **Munkamenet:** változtatás mentésekor, ha az utolsó változás óta 40 perc telt el, vagy a munkamenet már 2 órája tart, új munkamenet indul. Az új munkamenet első változott sora elé elválasztó kerül (hullámos vonal a kezdés idejével).
- **Mentés:** a fájl `meta`, `sessions`, `last` és `tail` kulcsokban tárolja az előzményeket. A többi kulcs (pl. `ranges`) megmarad.
- **Előzmény:** a mentéskor a mentett és az új szöveg különbségéből épül. Módosításnál az előző szöveg és a munkamenet kerül a sorhoz; üres sor hozzáadása `+`, törölt sor `-` jelet kap (a törölt sorok a sor elé kerülnek).
- **Asztal:** elválasztó és relatív sorszám (az aktuális sor az utolsó munkamenet kezdetétől számozódik). Előzmény nincs látható felületen.
- **Mobil:** a sor jobb szélén pötty (módosítás), `+` (hozzáadás), `-` (törlés). Koppintásra lenyílik az előzmények listája.
- **Ismert hiányosságok:** a mobil nézet nem rajzolja ki az elválasztókat; csak szövegváltozás számít módosításnak (szekció-jelölés-változás nem); a törölt sor a sor elé kerül, nem a pontos helyére.

## Feladatok (`d_app/lib/tasks/`)

Önálló lap (asztalon a lapok között, mobilon a parancs menüben a Zene és a Beállítások között). Ugyanaz az oldal mindkét platformon.

- Fájlok: `tasks_model.dart` (modell, gyors bevitel elemzése, nézetek szűrése), `tasks_store.dart` (betöltés, mentés, visszavonás, `kTasks`), `tasks_page.dart` (oldal, billentyűk, szerkesztő lap).
- Tárolás: `appdata/feladat/tasks.json` a Drive "D" mappájában (`kTasksPath`). Mentés 1 mp-es késleltetéssel.
- Nézetek: **Ma** (határidő ma vagy korábbi, a lejártak is), **Közelgő** (jövőbeli határidő), **Mind** (minden nyitott), **Kész**. Címkére szűrés a címkesorral.
- Gyors bevitel: a mező Enterrel ad hozzá. Jelölések: `#címke`, `!` / `!!` / `!!!` (prioritás), `@ma`, `@holnap`, `@2026-12-05` (határidő). Ma-nézetben a határidő alapból ma, címkeszűrőnél a címke alapból a szűrt címke.
- Koppintás a körre: kész / nyitott. Koppintás a sorra: szerkesztő lap (cím, határidő, prioritás, címkék, törlés).
- Törlés: mobilon balra húzással, asztalon `d`-vel; mindkettő visszavonható (`u`, vagy a felugró gomb).
- Asztali billentyűk (ha a lap fókuszban van): `j`/`k` vagy nyilak: kijelölés; `h`/`l`: nézetváltás; `Space`/`x`: kész; `Enter`/`e`: szerkesztés; `d`/`Del`: törlés; `u`: visszavonás; `n`/`i`: gyors bevitel; `Esc`: vissza a listára.
- Ismert hiányosságok: nincs keresés, nincs alfeladat és ismétlődő feladat, a több eszköz közti szinkron nem kezelt (utolsó mentés nyer).

## Build és futtatás

```sh
cd d_app
flutter run -d linux
```

## Ismert hiányosságok

- Mentés, fájlkezelés, napló- és feladatfunkció nincs.
- Mobilon (Android/iOS) egyszerű szövegszerkesztő fut (`mobile_editor.dart`), ugyanazokat a Drive-fájlokat használja, mint asztalon (`storage_paths.dart`). A mobil mentés a háttérbe kerüléskor azonnal fut. Nem lett lefordítva/tesztelve, a felhasználó teszteli.
- A kódot ebben a munkakörnyezetben nem tudtuk lefordítani (nincs Flutter SDK), a működést a felhasználó tesztelte.
- Egy másik gépen (asztali Linux) a fekete ablakos hiba fennállt egy korábbi állapotban; a laptopon működött. Az ok nincs tisztázva.
- Egy QTask-sor hosszú szövege elipszissel csonkolódik (nincs többsoros tördelés a panelben).
- A szerkesztő betűtípusa arányos (Inter), a kódblokk monospace (JetBrains Mono).
- A `test/widget_test.dart` az aktuális appot ellenőrzi, de a szerkesztő `google_fonts`-ot használ, ami futtatáskor hálózatot kérhet.
