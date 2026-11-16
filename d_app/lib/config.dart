// Beállítások. Ezeket érdemes itt átírni.

// A vázlat-lista panel neve (státuszsor, értesítések).
const String kPanelName = "QTask";

// Hány sor látszik a panelből alapból (ennyi sorra törnek a szövegek).
const int kPanelBaseRows = 5;

// Fókuszban a kijelöléstől lefelé hány elem látszik.
const int kPanelBelow = 4;

// Google OAuth kliens-azonosító (nem titok, desktop/mobil appban nyilvános).
const String kGoogleClientId =
    "534920409300-fpg3vub9593drvkk06crjff2jb3l5pdn.apps.googleusercontent.com";

// Kliens-titkos kulcs: a store.sh tárolja, build-paraméterként adod meg:
// flutter run -d linux --dart-define=GOOGLE_CLIENT_SECRET=$(cat ~/.config/d-app/client_secret)
const String kGoogleClientSecret = String.fromEnvironment("GOOGLE_CLIENT_SECRET");
