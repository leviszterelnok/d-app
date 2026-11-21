import "package:flutter/material.dart";

// Beállítások. Ezeket érdemes itt átírni.

// A vázlat-lista panel neve (státuszsor, értesítések).
const String kPanelName = "QTask";

// Hány sor látszik a panelből alapból (ennyi sorra törnek a szövegek).
const int kPanelBaseRows = 5;

// Fókuszban a kijelöléstől lefelé hány elem látszik.
const int kPanelBelow = 4;

// Google OAuth kliens-azonosító (nem titok, desktop/mobil appban nyilvános).
// Régi kliens (Nov 8, 2026), nem használjuk:
// const String kGoogleClientId =
//     "534920409300-fpg3vub9593drvkk06crjff2jb3l5pdn.apps.googleusercontent.com";
const String kGoogleClientId =
    "534920409300-g2vfo869cgc1104ieq8ls7c32ba7smtp.apps.googleusercontent.com";

// Egyetlen kiemelő szín minden kijelöléshez (kurzor, kijelölés, aktív lap, osztás).
// Ugyanaz, mint az eddigi vim-kurzor színe (Colors.green).
// Kivétel: a beviteli (INPUT) mód saját kék színei.
const Color kAccent = Colors.green;
