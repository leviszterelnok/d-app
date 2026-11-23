import "dart:convert";

import "cloud/drive_client.dart";
import "storage_paths.dart";

// A napló egy JSON fájl: a sorok (szöveg, szekció-jelölő, szint) és a QTask.
// v1 (régi): {"lines": [str], "sec": [bool]} + külön qtask.json.
// v2 (régi): {"v": 2, "lines": [{"t", "s"?, "l"?}], "qtask": [...]}, a szöveg szintje hatókörből jön.
// v3 (új): {"v": 3, "lines": [{"t", "s"?, "l"?}], "qtask": [...]}, minden sor szintje ki van írva.
const int kJournalVersion = 3;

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
  final List<int> lvl; // a sor behúzási szintje (szekciósornál a szekció szintje)
  final List<Map<String, String>> qtask;
  // régi (v1/v2) fájlok nyers tartalma, ha ebből lett átalakítva (backuphoz)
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

// Szekciók hatóköre. Egy nyitott szekció zárul azonos vagy kisebb szintű szekciónál,
// vagy két üres sornál. Soronként visszaadja a szintet: szekciósornál a saját szintjét,
// egyébként a legbelső nyitott szekció szintje + 1. Az upto sor előtti nyitott szekciók
// szintjei az openOut-ba kerülnek.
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
      out.add(lvl[i]);
      open.add(lvl[i]);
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

List<Map<String, String>> _parseQtaskList(List items) => [
      for (final e in items)
        {
          "name": (e as Map)["name"] as String,
          "base": e["base"] as String,
        },
    ];

List<Map<String, String>> _parseQtaskRaw(String? raw) =>
    raw == null ? [] : _parseQtaskList(jsonDecode(raw) as List);

// Betöltés. A v1 és v2 fájlt átalakítjuk: a régi nyers tartalom a dokban marad (backuphoz).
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
  if (v == kJournalVersion || v == 2) {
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
    if (v == 2) {
      return JournalDoc(
        lines: lines,
        sec: sec,
        lvl: depthsFrom(lines, sec, lvl),
        qtask: qtask,
        legacyJournal: journal,
        legacyQtask: qtaskRaw,
      );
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
