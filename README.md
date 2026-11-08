# D

A D Androidon és Linuxon közvetlenül a Google Drive-ot használja, nem egy
helyi mappát. Bejelentkezés után létrehoz a Drive-ban egy saját `D` mappát,
és a fájlkezelőből feltöltött vagy létrehozott fájlokat és mappákat kezeli.
Szövegfájlok a Novident Editor valódi Vim-emulációjával nyílnak meg. Az editor
megtartja a `.txt` fájlok nyers szövegét, indításkor az utoljára szerkesztett
fájlt nyitja meg, és az Explorer alapból rejtve marad egyetlen fájl esetén.
Mappán a fájlkezelő műveleti menüjéből válaszd a **Megnyitás szerkesztőben**
lehetőséget a mappa Explorerrel történő megnyitásához. Az alsó konzolsáv
mindig mutatja az editor módját, és kezeli a `:w`, `:q`, `:q!`, `:wq`, `:x`
és `/keresés` parancsokat.

A D desktopon teljes képernyős munkaterületet, telefonon külön mobilos
kezdőképernyőt használ. Mobilon az appok teljes képernyőn nyílnak, nem
asztali ablakokban vagy dokk felett. A kezdőképernyő tetejéről lehúzva, illetve
a lefelé mutató nyílra koppintva nyílik meg a kereshető app-indító. Desktopon a
`Super+Space` nyitja meg ugyanezt az indítót. A Fájlok, Szövegszerkesztő, TODO
és Beállítások appok egymástól külön nyílnak meg.
Az indítóban a **Gyors feladat** művelet is elérhető. A desktop szerkesztő Vim
módot használ; mobilon közvetlen érintéses szövegszerkesztés van Vim-parancsok
nélkül.

Első használatkor Google-bejelentkezés, majd PIN létrehozása szükséges. A
későbbi indítások a PIN-kódot kérik; Beállításokból az eszköz azonnal
zárolható. A Beállítások appban módosítható a téma, profilkép állítható be,
és megtekinthető a verzió. A megjelenés csak színpalettákat vált; választható
többek között Porcelán, Grafit, Zsálya, Óceán, Levendula, Terrakotta, Rózsa
és Éjfél.

Az ablakok címsorát húzva mozgathatók; a címsor dupla kattintással
maximalizálható, a jobb alsó sarokkal átméretezhető. A fájlkezelőben a
Legutóbbi és Kedvencek nézet is elérhető. A műveleti állapotok, hibák és
értesítések a jobb felső sarokban, egymás alatt jelennek meg; a feltöltés
előrehaladása is látható.

A TODO appban feladatokhoz jegyzet, kategória, prioritás, határidő és
emlékeztető rendelhető; a feladatok naptári nézetben is megjelennek. A
feladatok és az app beállításai a Drive `D_profile/settings.json` fájljában
szinkronizálódnak. Androidon az emlékeztetők helyi értesítések, és
engedélykérés után újraindításkor is ütemezettek maradnak. Linuxon a
desktopos értesítéseket az app futása alatt időzíti.

A gyorsbillentyűk közé tartozik a `Super+Space` (app-indító), `Ctrl+S`
(szerkesztő mentése), `Ctrl+R` (fájlok frissítése), `Ctrl+N` (új szövegfájl),
`Alt+F4` (ablak bezárása), `Super+↓` (minimalizálás), `Super+↑` (teljes
méret), `Ctrl+Shift+L` (zárolás) és `Alt+Tab` (ablakváltás). A Beállításokban
kategóriánként módosíthatók: a kombinációt billentyűnyomással rögzítheted
(az önálló Super is választható) vagy beírhatod; az ütköző kombinációkat az
app elutasítja. Az alkalmazások megnyitása és a TODO gyors feladatfelvétel az
indítóból érhető el.

## Google Drive-kapcsolat beállítása

A szükséges azonosítók a Google OAuth-kliensazonosítói. **Nem API-kulcsok**,
és nem jelszavak. Az app két azonosítót kér: egy Androidhoz valót, valamint
egy Linuxosat.

### 1. Google Cloud-projekt és Drive API

1. Nyisd meg a [Google Cloud Console-t](https://console.cloud.google.com/).
2. Jelentkezz be abba a Google-fiókba, amelyikkel majd a Drive-ot használod.
3. Felül a projektválasztónál válaszd az **Új projekt** lehetőséget, adj neki
   egy nevet (például `D workspace`), majd hozd létre és válaszd ki.
4. Nyisd meg az **API-k és szolgáltatások → API-k és szolgáltatások
   engedélyezése** menüt.
5. Keress rá a **Google Drive API**-ra, nyisd meg, és nyomd meg az
   **Engedélyezés** gombot.

### 2. OAuth-hozzájárulás képernyő

1. A projektben nyisd meg a **Google Auth Platform → Branding** oldalt. Ha
   felajánlja a platform beállítását, kezdd el.
2. Az alkalmazás neve lehet `D`; adj meg egy támogatási e-mail-címet.
3. Az **Audience** oldalon válaszd az **External** lehetőséget, ha ez
   személyes Gmail-fiók. Ha csak a saját fiókoddal próbálod, hagyd az appot
   **Testing** módban, és az **Test users** résznél add hozzá ugyanazt a
   Google-fiókot.
4. A **Data Access** résznél engedélyezd a Drive-fájl hozzáférést:
   `https://www.googleapis.com/auth/drive.file`. A bejelentkezés a
   Google-fiók alapvető nevét, e-mail-címét és profilképét is elkéri.

Google belépéskor továbbra is kérheti a fiók jelszavát, az authenticatoros
megerősítést, vagy tesztalkalmazásra vonatkozó figyelmeztetést. Ezeket a D
nem kerüli meg. Teszt módban a Google a frissítő bejelentkezési tokent hét nap
után lejárathatja, ezért ilyenkor újra be kell jelentkezni.

### 3. Android OAuth-azonosító

Az Android-azonosítóhoz az alkalmazás csomagneve és aláírókulcsának SHA-1
ujjlenyomata kell.

1. Nyiss egy terminált azon a Linux-gépen, ahol a projekt van.
2. Futtasd ezt az ujjlenyomat lekéréséhez:

   ```sh
   keytool -list -v \
     -alias androiddebugkey \
     -keystore "$HOME/.android/debug.keystore" \
     -storepass android \
     -keypass android
   ```

3. A kimenetben keresd meg a `SHA1:` sort. A kettőspontokkal elválasztott
   értéket másold ki. Ha a `keytool` parancs nem található, telepíts Java
   JDK-t, vagy futtasd a parancsot a JDK `bin` mappájából.
4. A Google Auth Platform **Clients** oldalán válaszd a **Create client**
   lehetőséget, kliens-típusnak az **Android** típust.
5. Csomagnévnek pontosan ezt írd be:
   `dev.dworkspace.d_app`
6. SHA-1 ujjlenyomatnak illeszd be a 3. lépésben kimásolt értéket, majd hozd
   létre a klienst.
7. Hozz létre egy második klienst is **Web application** típussal. Ennek a
   kliensazonosítója lesz az Android **server client ID**-ja. Ennél a D
   jelenlegi beállításához nem kell átirányítási URI-t megadnod. A már
   létrehozott **D Drive Access** kliens Desktop típusú, ezért az csak Linuxon
   használható; ezt ne illeszd be Androidhoz.

### 4. Linux OAuth-azonosító

1. A **Clients** oldalon válaszd ismét a **Create client** lehetőséget.
2. Kliens-típusnak válaszd a **Desktop app** típust, adj neki egy nevet
   (például `D Linux`), majd hozd létre.
3. A Linuxos belépés a rendszerböngészőt nyitja meg, és egy ideiglenes
   helyi visszatérési címet használ. A D a kliensazonosítót és a client
   secretet is használja a tokenek cseréjéhez. A secretet soha ne küldd el
   senkinek; az asztali alkalmazásba épített secret nem tekinthető titkosnak.

Mindhárom létrehozott kliensnél másold ki a **Client ID** értéket, amely
általában `apps.googleusercontent.com` végű. Ezt használd, ne az API key
értékét. A Linux Desktop kliens secretjét külön, kizárólag a helyi build
rejtett bekérésekor add meg.

### 5. Azonosítók megadása és build

A build indításakor a `build.sh` rejtett bevitellel bekéri a Linux Desktop
client secretet, így az nem kerül a parancselőzményekbe. Androidhoz a Web
kliensazonosítót add meg a terminálban, majd futtasd a buildet:

```sh
export GOOGLE_ANDROID_SERVER_CLIENT_ID="IDE_JÖN_A_WEB_CLIENT_ID"
./build.sh
```

Az Android buildhez az Android SDK 37-es platformja szükséges; a projekt
Android Gradle Plugin 9.1.1-et és core library desugaringet használ az
értesítések ütemezéséhez.

Csak Android APK építéséhez nem kell Linux OAuth client secretet megadni:

```sh
export GOOGLE_ANDROID_SERVER_CLIENT_ID="IDE_JÖN_A_WEB_CLIENT_ID"
./build.sh android
```

Ez a release APK-t ide készíti: `build/app/outputs/flutter-apk/app-release.apk`.
Az emulátoros vagy csatlakoztatott eszközön futtatott debug buildhez:

```sh
./debug.sh android IDE_JÖN_A_WEB_CLIENT_ID
```

A D Drive Access Linux kliensazonosítója már be van állítva az appban. A
secretet a Google Cloud Console **Clients** oldalán a megfelelő Desktop
klienst megnyitva keresd meg. Ha korábban elküldted vagy nyilvánosságra került,
előbb vond vissza és generálj újat. A Web kliensazonosító csak abban a
terminálablakban él, ezért bezárás után a következő Android-build előtt állítsd
be újra. A Linux secret csak a Linux buildbe kerül, az Android APK-ba nem. A
kész Android APK:
`build/app/outputs/flutter-apk/app-release.apk`; a Linux program az egész
`build/linux/x64/release/bundle/` mappa részeként futtatható. A két azonosítót
ne tedd nyilvános forráskódba, és ne küldj jelszót, authenticator-kódot vagy
client secretet.

Az első bejelentkezéskor egyszer létrehozott közös PIN minden eszközön azonos.
A Drive `D_profile/shared_pin.json` fájljában csak sózott PBKDF2-ellenőrző
adat tárolódik, maga a PIN nem. Új eszközön Google-belépés után ezt a közös
PIN-t kell megadni. A Google frissítő token eszközönként, a PIN-ből
származtatott kulccsal és AES-256-GCM használatával titkosítva kerül az adott
eszköz alkalmazás-adattárába. Ehhez nem kell GNOME Keyringet, KDE Walletet
vagy más rendszerkulcstárat telepíteni.

A PIN a Profil és biztonság beállításban módosítható. Más eszközök a régi
PIN-nel titkosított helyi Google-tokenjük miatt ilyenkor újra Google-lel
csatlakoznak; utána az új közös PIN-t használják. A PIN elfelejtésekor a helyi
kapcsolat törölhető és újra hitelesíthető; a Drive-fájlok megmaradnak. A rövid
PIN offline próbálgatás ellen gyengébb, ezért legalább 6 számjegyű, nem
könnyen kitalálható PIN-t válassz.

A megjelenési beállítások és a kiválasztott profilkép a Drive gyökerében lévő
`D_profile/settings.json` fájlban, illetve a feltöltött képfájlban tárolódnak.
A feladatok, a Legutóbbi lista, a Kedvencek és a háttérkép hivatkozása a
`D/appdata/x.json` fájlba kerül; a háttérképfájl is a `D/appdata` mappába
kerül. A sózott PIN-ellenőrző a `D_profile/shared_pin.json` fájlban marad.
Így a beállítások és az appadatok ugyanazzal a Google-fiókkal más eszközön is
elérhetők. A kiválasztott téma gyorsítótárként helyben is megmarad, hogy a
bejelentkezési képernyő se váltson vissza az alapértelmezett témára. Az
eszközönként titkosított bejelentkezési tokenek nem kerülnek a Drive-ra.

A feltöltés vagy Drive-profil mentése közben a D megvárja a folyamat végét,
mielőtt a felhasználó bezárja az appot vagy egy ablakot. Androidon ez a
rendszer Vissza műveletére érvényes; a rendszer által kényszerített leállítást
vagy az alkalmazáskezelőből történő kényszerített bezárást az app nem tudja
megakadályozni. Linuxon az ablakbezárás a folyamatban lévő Drive-mentésig és
feltöltésig vár.

## Fontos a Drive-fájlokról

A `drive.file` jogosultság korlátozott: D az általa létrehozott vagy a D
fájlkezelőjén keresztül feltöltött fájlokat kezeli, a Drive-od többi
fájljához nem fér hozzá. Ha egy fájlt a Drive webes felületén teszel a D
mappába, előfordulhat, hogy a Google nem ad hozzáférést a D appnak. Az app
által kezelt `D` mappa más eszközön is elérhető ugyanazzal a Google-fiókkal.
A Google által kért ellenőrzést és többfaktoros bejelentkezést nem lehet az
appból kikapcsolni vagy megkerülni.

## Fejlesztői futtatás

Az azonosítókat beállító terminálból:

```sh
./debug.sh linux
```

Android-eszközön vagy telepített emulátoron:

```sh
./debug.sh android IDE_JÖN_A_WEB_CLIENT_ID
```

Az Android server client ID argumentumként is megadható; ha elhagyod, a
script futás közben bekéri. Linuxhoz továbbra is a
`GOOGLE_LINUX_DESKTOP_CLIENT_SECRET` környezeti változót kéri.

Ha nincs csatlakoztatott Android-eszköz, a script elindítja az első telepített
Android emulátort. Ha emulátor sincs telepítve, automatikusan egy
430×932-es, telefonméretű Linux-előnézet nyílik meg; ez a mobilos felület
megjelenését mutatja demóadatokkal, Google Drive-belépés nélkül. Valódi Android
futtatáshoz telepíts Android emulátort és hozz létre benne egy virtuális
eszközt az Android Studio Device Managerével, vagy csatlakoztass USB-hibakeresésre
beállított telefont.

Mindkét cél teljes képernyőt kér; Androidon a rendszer kezelősávjai
ideiglenesen, képernyőszélről történő suhintással jeleníthetők meg.
