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

// Szintek és jelölők átvitele szövegváltozás után (mobil): az eleji és végi egyező
// sorok adatai megmaradnak, a változott rész új sor (szint 0, nem fejléc).
({List<bool> sec, List<int> lvl}) alignMeta(
  List<String> oldLines,
  List<bool> oldSec,
  List<int> oldLvl,
  List<String> newLines,
) {
  final sec = List<bool>.filled(newLines.length, false);
  final lvl = List<int>.filled(newLines.length, 0);
  var p = 0;
  while (p < oldLines.length &&
      p < newLines.length &&
      oldLines[p] == newLines[p]) {
    sec[p] = oldSec[p];
    lvl[p] = oldLvl[p];
    p++;
  }
  var s = 0;
  while (s < oldLines.length - p &&
      s < newLines.length - p &&
      oldLines[oldLines.length - 1 - s] == newLines[newLines.length - 1 - s]) {
    sec[newLines.length - 1 - s] = oldSec[oldLines.length - 1 - s];
    lvl[newLines.length - 1 - s] = oldLvl[oldLines.length - 1 - s];
    s++;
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
