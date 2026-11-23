import "dart:convert";

import "cloud/drive_client.dart";
import "storage_paths.dart";

// A napló egy JSON fájl: a sorok (szöveg, szekció-jelölő, szint) és a QTask.
// v1 (régi): {"lines": [str], "sec": [bool]} + külön qtask.json.
// v2 (új): {"v": 2, "lines": [{"t", "s"?, "l"?}], "qtask": [{"name", "base"}]}.
const int kJournalVersion = 2;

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
  final List<bool> sec; // szekció-e a sor
  final List<int> lvl; // szekció szintje (alszekciókhoz)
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

List<Map<String, String>> _parseQtask(String? raw) {
  if (raw == null) return [];
  final items = jsonDecode(raw) as List;
  return [
    for (final e in items)
      {
        "name": (e as Map)["name"] as String,
        "base": e["base"] as String,
      },
  ];
}

// Betöltés: v2 közvetlenül, v1 átalakítva (a régi nyers tartalom megmarad a dokban).
JournalDoc decodeJournal(String? journal, String? qtaskRaw) {
  final qtask = _parseQtask(qtaskRaw);
  if (journal == null) {
    return JournalDoc(
      lines: [""],
      sec: [false],
      lvl: [0],
      qtask: qtask,
      legacyQtask: qtaskRaw,
    );
  }
  final m = jsonDecode(journal) as Map<String, dynamic>;
  if (m["v"] == kJournalVersion) {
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
      return JournalDoc(lines: [""], sec: [false], lvl: [0], qtask: qtask);
    }
    return JournalDoc(lines: lines, sec: sec, lvl: lvl, qtask: qtask);
  }
  // v1
  var lines = List<String>.from(m["lines"] as List);
  var sec = List<bool>.from(m["sec"] as List);
  if (lines.isEmpty) lines = [""];
  if (sec.length != lines.length) {
    sec = List<bool>.generate(lines.length, (_) => false);
  }
  return JournalDoc(
    lines: lines,
    sec: sec,
    lvl: List<int>.generate(lines.length, (_) => 0),
    qtask: qtask,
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
    await drive.write("$kJournalBackupDir/napló-v1-$stamp.json", journal);
  }
  if (qtask != null) {
    await drive.write("$kJournalBackupDir/qtask-v1-$stamp.json", qtask);
  }
}
