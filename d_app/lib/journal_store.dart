import "dart:convert";

import "cloud/drive_client.dart";
import "storage_paths.dart";

// A napló egy JSON fájl. Csak a szekciófejlécek szintje van tárolva; a szöveg
// szintjét a szerkezet adja (a legbelső nyitott szekció szintje + 1).
// v1 (régi): {"lines": [str], "sec": [bool]} + külön qtask.json.
// v2/v3 (régi): {"v", "lines": [{"t", "s"?, "l"?}], "qtask": [...]}, a "l" minden sornál lehetett.
// v4 (új): {"v": 4, "lines": [{"t", "s"?, "l"? (csak fejlécnél)}], "qtask": [...]}.
const int kJournalVersion = 4;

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
  // a sor megjelenítési szintje (fejlécnél a fejléc szintje, szövegnél a szerkezetből)
  final List<int> lvl;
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
            if (d.sec[i] && d.lvl[i] != 0) "l": d.lvl[i],
          },
      ],
      "qtask": d.qtask,
    });

// Szekciók szerkezete. Soronként a megjelenítési szint: fejlécnél a fejléc szintje
// (legfeljebb a nyitott szekció szintje + 1), szövegnél a legbelső nyitott szekció
// szintje + 1. Egy nyitott szekció zárul azonos vagy kisebb szintű fejlécnél, vagy
// két üres sornál. Az upto sor előtt nyitott szekciók szintjei az openOut-ba kerülnek.
List<int> depthsFrom(
  List<String> lines,
  List<bool> sec,
  List<int> lvl, {
  int? upto,
  List<int>? openOut,
}) {
  final n = upto ?? lines.length;
  final out = <int>[];
  final open = openOut ?? <int>[];
  open.clear();
  var blanks = 0;
  for (var i = 0; i < n; i++) {
    if (sec[i]) {
      blanks = 0;
      while (open.isNotEmpty && open.last >= lvl[i]) {
        open.removeLast();
      }
      // a fejléc szintje legfeljebb a nyitott szekció alatti szint lehet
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
  if (v == kJournalVersion || v == 2 || v == 3) {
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
    final qtask = _parseQtaskList(m["qtask"] as List? ?? []);
    return JournalDoc(
      lines: lines,
      sec: sec,
      lvl: depthsFrom(lines, sec, lvl),
      qtask: qtask,
      legacyJournal: v == kJournalVersion ? null : journal,
      legacyQtask: v == kJournalVersion ? null : qtaskRaw,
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
    lvl: depthsFrom(lines, sec, zero),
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
