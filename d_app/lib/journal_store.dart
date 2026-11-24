import "dart:convert";

import "cloud/drive_client.dart";
import "storage_paths.dart";

// A napló egy JSON fájl. Minden sor: szöveg, szekció-jelölő (fejléc-e) és szint.
// A szint a blokk mélysége: fejléc szintje = a szülő blokk szintje, a tartalma eggyel beljebb.
// v1–v4: régi formátumok, csak a szövegsorok (a régi nyers tartalom backupolva).
// v5/v7: {"t", "s"?, "l"?} sorok. v6: csak szövegsorok.
const int kJournalVersion = 7;

class JournalDoc {
  JournalDoc({
    required this.lines,
    required this.sec,
    required this.lvl,
    required this.qtask,
    this.legacyJournal,
    this.legacyQtask,
  });

  final List<String> lines;
  final List<bool> sec; // fejléc-e a sor
  final List<int> lvl; // a sor szintje (blokk-mélység)
  final List<Map<String, String>> qtask;
  // régi fájlok nyers tartalma, ha ebből lett átalakítva (backuphoz)
  final String? legacyJournal;
  final String? legacyQtask;

  bool get migrated => legacyJournal != null || legacyQtask != null;
}

String encodeJournal(JournalDoc d) => jsonEncode({
      "v": kJournalVersion,
      "lines": [
        for (var i = 0; i < d.lines.length; i++)
          {
            "t": d.lines[i],
            if (d.sec[i]) "s": true,
            if (d.lvl[i] != 0) "l": d.lvl[i],
          },
      ],
      "qtask": d.qtask,
    });

// Szekció-jelölők és szintek követése szövegváltozás után (mobil). Ugyanannyi sornál
// minden sor az eddigi adatát megtartja. Változó sorszámnál az eleji és végi egyező
// sorok adatai megmaradnak; a középső új sorok a fölöttük lévő blokk tartalmába kerülnek.
// Törölt fejléc: a utána következő tartalom szintje eggyel csökken.
({List<bool> sec, List<int> lvl}) reconcileMeta(
  List<String> oldLines,
  List<bool> oldSec,
  List<int> oldLvl,
  List<String> newLines,
) {
  if (oldLines.length == newLines.length) {
    return (sec: List<bool>.of(oldSec), lvl: List<int>.of(oldLvl));
  }
  var pre = 0;
  while (pre < oldLines.length &&
      pre < newLines.length &&
      oldLines[pre] == newLines[pre]) {
    pre++;
  }
  var suf = 0;
  while (suf < oldLines.length - pre &&
      suf < newLines.length - pre &&
      oldLines[oldLines.length - 1 - suf] == newLines[newLines.length - 1 - suf]) {
    suf++;
  }
  final sec = <bool>[];
  final lvl = <int>[];
  for (var i = 0; i < pre; i++) {
    sec.add(oldSec[i]);
    lvl.add(oldLvl[i]);
  }
  for (var i = pre; i < newLines.length - suf; i++) {
    // a szerkesztés kezdősora megtartja a jelölőjét és szintjét (pl. fejléc után Enter)
    if (i == pre && pre < oldLines.length) {
      sec.add(oldSec[pre]);
      lvl.add(oldLvl[pre]);
      continue;
    }
    final prevLvl = i > 0 ? lvl[i - 1] : 0;
    final prevSec = i > 0 && sec[i - 1];
    sec.add(false);
    lvl.add(prevLvl + (prevSec ? 1 : 0));
  }
  // a törölt középső fejlécek alatti tartalom eggyel feljebb kerül
  final removedHeaders = [
    for (var i = pre; i < oldLines.length - suf; i++)
      if (oldSec[i]) i,
  ];
  for (var i = 0; i < suf; i++) {
    final oldIdx = oldLines.length - suf + i;
    var up = 0;
    for (final h in removedHeaders) {
      if (oldLvl[h] < oldLvl[oldIdx]) up++;
    }
    sec.add(oldSec[oldIdx]);
    final nl = oldLvl[oldIdx] - up;
    lvl.add(nl < 0 ? 0 : nl);
  }
  return (sec: sec, lvl: lvl);
}

List<Map<String, String>> _parseQtaskList(List items) => [
      for (final e in items)
        {
          "name": (e as Map)["name"] as String,
          "base": e["base"] as String,
        },
    ];

List<Map<String, String>> _parseQtaskRaw(String? raw) =>
    raw == null ? [] : _parseQtaskList(jsonDecode(raw) as List);

// Betöltés. A régi formátumokat átalakítjuk; a régi nyers tartalom a dokban marad (backuphoz).
JournalDoc decodeJournal(String? journal, String? qtaskRaw) {
  if (journal == null) {
    return JournalDoc(
      lines: [""],
      sec: [false],
      lvl: [0],
      qtask: _parseQtaskRaw(qtaskRaw),
      legacyQtask: qtaskRaw,
    );
  }
  final m = jsonDecode(journal) as Map<String, dynamic>;
  final v = m["v"];
  if (v == 2 || v == 3 || v == 4 || v == 5 || v == 6 || v == kJournalVersion) {
    final lines = <String>[];
    final sec = <bool>[];
    final lvl = <int>[];
    for (final e in m["lines"] as List) {
      if (e is String) {
        lines.add(e);
        sec.add(false);
        lvl.add(0);
      } else {
        final map = e as Map<String, dynamic>;
        lines.add(map["t"] as String);
        sec.add(map["s"] == true);
        lvl.add((map["l"] as int?) ?? 0);
      }
    }
    if (lines.isEmpty) {
      lines.add("");
      sec.add(false);
      lvl.add(0);
    }
    final isNew = v == kJournalVersion;
    return JournalDoc(
      lines: lines,
      sec: sec,
      lvl: lvl,
      qtask: _parseQtaskList(m["qtask"] as List? ?? []),
      legacyJournal: isNew ? null : journal,
      legacyQtask: isNew ? null : qtaskRaw,
    );
  }
  // v1
  final lines = List<String>.from(m["lines"] as List);
  if (lines.isEmpty) lines.add("");
  return JournalDoc(
    lines: lines,
    sec: List<bool>.filled(lines.length, false),
    lvl: List<int>.filled(lines.length, 0),
    qtask: _parseQtaskRaw(qtaskRaw),
    legacyJournal: journal,
    legacyQtask: qtaskRaw,
  );
}

// A régi fájlokat a backup mappába másolja (új névvel, nem írja felül és nem törli).
// Hiba esetén dob, így az új formátum nem íródik át.
Future<void> backupLegacy(
  DriveClient drive,
  String? journal,
  String? qtask,
) async {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  if (journal != null) {
    await drive.write("$kJournalBackupDir/napló-régi-$stamp.json", journal);
  }
  if (qtask != null) {
    await drive.write("$kJournalBackupDir/qtask-régi-$stamp.json", qtask);
  }
}
