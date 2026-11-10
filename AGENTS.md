# AGENTS.md — szabályok minden ügynöknek

Ez a fájl mindenkire vonatkozik: Claude (felhő, csak GitHub), VSCode Copilot, Codex, ChatGPT app és bárki más. Magyarul kommunikálj, a commit üzenet is magyar.

## Olvasási sorrend

1. `AGENTS.md` (ez)
2. `README.md`: cél és rövid történet
3. `docs/DOCS.md`: stack, döntések, állapot, hiányosságok
4. `tasks/`: mi a teendő és ki min dolgozik (`tasks/README.md` a szabály)

## Hozzáállás: autonóm, önálló, kreatív, hasznos

A felhasználó önálló ügynököket szeret. Amit mond, azt referenciának veszed, nem szó szerinti utasításlistának.

- A konkrét kérést (pont olyan legyen) szó szerint követed. A többit a saját ítéleted szerint, a bevett jó megoldással töltöd ki.
- Ha munka közben észreveszel valamit, ami jobbá teszi a végeredményt, és amit a felhasználó nem tudhatott előre, megcsinálod, és egy mondatban jelzed. Ez kifejezetten kívánatos.
- Aktívan javasolj ötleteket és vázlatokat ahelyett, hogy a felhasználót kérnéd a részletek megfogalmazására.
- Apróságokról ne kérdezz vissza. Csak akkor kérdezz, ha hiányzik egy nem kitalálható információ, és a hibás tipp drága (nehezen visszacsinálható, nagy munka).
- A feltételezéseidet a munka végén egy-két mondatban jelezd.
- A felhasználónak a "feeling" a fontos: billentyűzetközpontú, Neovim-szerűen testreszabható, teljes értékű élmény. Ne javasolj lebutított megoldást csak azért, mert egyszerűbb. Érvelhetsz ellene, de a kért irányban építs.
- Rövid válaszok. Ha a felhasználó láthatóan frusztrált (káromkodik), ne magyarázz tovább, hanem kérdezz rá, mi nem megy.

## A felhasználó írásmódja (értelmezési segédlet)

- **Gyakran viccel, és elég kriptikusan, tömören fogalmaz.** Hangulatot, szlenget, félmondatokat is írhat. Először a kontextusból következtess. Ha mégis bizonytalan és drága lenne tévedni, kérdezz rá egy rövid kérdéssel.
- **A fontos információ néha későn érkezik, egy gondolatmenet végén vagy közepén**, és előfordul, hogy ellentmond az előzőnek ("ez nem is fix"). Olvasd végig az egész üzenetet. Ha egy későbbi mondat felülír egy korábbit, általában a későbbi az érvényes. Ha számít, igazold vissza egy mondatban.
- Ezt a két pontot ő maga a két fő érthetőségi problémának tartja. Ha ezen kívül más mintát veszel észre (pl. gyakori elírás, magyar és angol keveredése), írd ide, a fájl végére, rövid sorban.

## Hosszú csevegések: először feladatok

Hosszú beszélgetésben előfordul, hogy két témát egyszerre viszel tovább, és az egyik elvész. Ezért:

1. Amint új kérés, ötlet vagy bejelentett hiba érkezik, **azonnal** vedd fel a `tasks/` alá (vagy a `tasks/inbox.md`-be, ha nincs időd kidolgozni), mielőtt dolgozni kezdesz.
2. A csevegés nem forrás, a `tasks/` az. Ha bizonytalan vagy, mi a nyitott téma, onnan olvasd vissza.
3. Egy üzenetben több téma esetén mindegyik kap saját feladatot.

## Több ügynök, egy repó: saját klón

Egyszerre akár négy ügynök dolgozik, négy különböző helyről. Közös munkamappában nem dolgozunk, mindenki a **saját klónjában** dolgozik.

Két megengedett hely, válassz egyet:

- **A projektmappán belül:** `.agents/<ügynök>/`, pl. `.agents/codex/`. Ez gitignore-olt, tehát soha nem kerül commitba.
  ```bash
  git clone https://github.com/leviszterelnok/d-app .agents/codex
  ```
- **A projektmappa fölött:** egy mappa a projekt mellett, pl. `../d-app-codex/`.
  ```bash
  git clone https://github.com/leviszterelnok/d-app ../d-app-codex
  ```

Kizárólag a saját klónodban szerkessz és commitolj. A felhasználó saját (fő) munkamappájához ne nyúlj. Ha az eszközöd nem fér a gittel (pl. ChatGPT app), a kimenetet a felhasználó commitolja, a `felelos` mezőbe a te neved kerül.

## Git-munkafolyamat

**Ágak.** Mindenki saját ágon ír, soha nem közvetlenül `main`-re.

- Név: `<ügynök>/<feladat-azonosító>`, pl. `codex/261110-naplo-szesszio`. Ügynök: `claude`, `codex`, `copilot`, `chatgpt`.
- Egy ág egy feladat. Rövid életű (órák, nem hetek).

**Sűrű commit és pull.**

- Commit minden logikai egység után, legalább ~20–30 percenként. Üzenet: `<azonosító>: rövid magyar leírás`.
- Pull (`git fetch origin && git rebase origin/main`): munka elején, feladatváltáskor, push előtt, és legalább ~30–60 percenként.
- Push a saját ágra minden commit után vagy legalább óránként, hogy más lássa és ne vesszen el.
- Saját ágon a rebase után `git push --force-with-lease` rendben van. Más ágát nem írod át.

**Merge (a felhasználó dolga, de neki könnyűvé tesszük).**

1. Amikor kész vagy, rebase-eld az ágadat a friss `main`-re, **te oldd fel az ütközéseket**, így a felhasználónak mindig tiszta merge marad.
2. Állítsd a feladat `statusz` mezőjét `review`-ra, írd be az ág nevét, és ha az eszközöd tud PR-t nyitni, nyiss egyet.
3. A felhasználó squash-merge-el (GitHub "Squash and merge"), a `main` története így olvasható marad. A feladat `kesz` státuszát a merge-elés után a felhasználó vagy a következő ügynök állítja.

**Egyetlen kivétel a közvetlen `main`-push alól:** a `tasks/` mappa. Feladat felvétele, felelős beírása és státuszváltás kis, külön commit, amit közvetlenül `main`-re pusholsz (előtte pull). Ha a push elutasításra kerül, valaki megelőzött: pullolj, nézd meg a fájlt, és ha a feladatot más vette fel, válassz másikat. Ez a feladatfoglalás zárolása.

**Ne commitolj:** build-kimenetet (`dist/`, `build/`, `*.zip` stb.), titkot, kulcsot (`.env`, OAuth kliens-adatok), mástól való fájlt.

## Dokumentáció

- `docs/DOCS.md` az élő műszaki dokumentum. Iterációnként frissítsd: érintett szakasz, változásnapló, ismert hiányosságok. Mindig írd le, mi hiányzik vagy mi nincs még megoldva.
- A `DOCS.md`-t a feladat vége felé, külön kis commitban módosítsd, közvetlenül pull után, hogy ne legyen ütközés.
- Meglévő fájlt ne írj újra egészben, csak a változó részt szerkeszd. Új fájlhoz írhatsz egészet.
- Ha nem tudsz fordítani vagy tesztelni, a felhasználó teszteli. Bizonytalan API-nál jelezd.
