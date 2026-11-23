import "dart:convert";

import "cloud/drive_client.dart";
import "storage_paths.dart";

// A napló egy JSON fájl. Minden sornak van szintje (behúzás), a fejléc egy jelölés.
// Gyerek az, ami beljebb van: a szint a fába rendezést adja, nincs külön hatókör.
// v1: {"lines": [str], "sec": [bool]} + külön qtask.json (régi).
// v2–v4: a szintek a régi szabályokkal (átalakítva, régi nyers tartalom backupolva).
// v5 (új): {"v": 5, "lines": [{"t", "s"?, "l"?}], "qtask": [...]}.
const int kJournalVersion = 5;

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
  final List<int> lvl; // a sor szintje (behúzása)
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

// Régi (v1–v4) szintek levezetése: a szöveg szintje a legbelső nyitott fejléc + 1.
// Csak az átalakításhoz kell.
List<int> _legacyDepths(List<String> lines, List<bool> sec, List<int> lvl) {
  final out = <int>[];
  final open = <int>[];
  var blanks = 0;
  for (var i = 0; i < lines.length; i++) {
    if (sec[i]) {
      blanks = 0;
      while (open.isNotEmpty && open.last >= lvl[i]) {
        open.removeLast();
      }
      final cap = open.isEmpty ? 0 : open.last + 1;
      final eff = lvl[i] < 0 ? 0 : (lvl[i] > cap ? cap : lvl[i]);
      out.add(eff);
      open.add(eff);
      continue;
    }
    if (lines[i].trim().isEmpty) {
      blanks++;
      if (blanks >= 2) open.clear();
    } else {
      blanks = 0;
    }
    out.add(open.isEmpty ? 0 : open.last + 1);
  }
  return out;
}

// Szintek átvitele szövegváltozás után (mobil): az eleji és végi egyező sorok szintje megmarad.
List<int> alignLevels(
  List<String> oldLines,
  List<int> oldLvl,
  List<String> newLines,
) {
  final out = List<int>.generate(newLines.length, (_) => 0);
  var p = 0;
  while (p < oldLines.length &&
      p < newLines.length &&
      oldLines[p] == newLines[p]) {
    out[p] = oldLvl[p];
    p++;
  }
  var s = 0;
  while (s < oldLines.length - p &&
      s < newLines.length - p &&
      oldLines[oldLines.length - 1 - s] == newLines[newLines.length - 1 - s]) {
    out[newLines.length - 1 - s] = oldLvl[oldLines.length - 1 - s];
    s++;
  }
  return out;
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
  if (v == 2 || v == 3 || v == 4 || v == kJournalVersion) {
    final lines = <String>[];
    final sec = <bool>[];
    final lvl = <int>[];
    for (final e in m["lines"] as List) {
      final map = e as Map<String, dynamic>;
      lines.add(map["t"] as String);
      sec.add(map["s"] == true);
      lvl.add((map["l"] as int?) ?? 0);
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
      lvl: isNew ? lvl : _legacyDepths(lines, sec, lvl),
      qtask: _parseQtaskList(m["qtask"] as List? ?? []),
      legacyJournal: isNew ? null : journal,
      legacyQtask: isNew ? null : qtaskRaw,
    );
  }
  // v1
  var lines = List<String>.from(m["lines"] as List);
  var sec = List<bool>.from(m["sec"] as List);
  if (lines.isEmpty) lines = [""];
  if (sec.length != lines.length) {
    sec = List<bool>.generate(lines.length, (_) => false);
  }
  final zero = List<int>.generate(lines.length, (_) => 0);
  return JournalDoc(
    lines: lines,
    sec: sec,
    lvl: _legacyDepths(lines, sec, zero),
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
