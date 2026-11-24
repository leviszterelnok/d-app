import "dart:convert";

import "cloud/drive_client.dart";
import "storage_paths.dart";

// A napló egy JSON fájl: a sorok szövege és a QTask lista. Nincs szekció és szint.
// v1–v4: régi formátumok, a szövegsorok átvételével (a régi nyers tartalom backupolva).
// v5: sorok szintje és szekció-jelölője volt, ezeket eldobjuk (a szöveg megmarad).
// v6 (új): {"v": 6, "lines": [str], "qtask": [...]}.
const int kJournalVersion = 6;

class JournalDoc {
  JournalDoc({
    required this.lines,
    required this.qtask,
    this.legacyJournal,
    this.legacyQtask,
  });

  final List<String> lines;
  final List<Map<String, String>> qtask;
  // régi fájlok nyers tartalma, ha ebből lett átalakítva (backuphoz)
  final String? legacyJournal;
  final String? legacyQtask;

  bool get migrated => legacyJournal != null || legacyQtask != null;
}

String encodeJournal(JournalDoc d) => jsonEncode({
      "v": kJournalVersion,
      "lines": d.lines,
      "qtask": d.qtask,
    });

List<Map<String, String>> _parseQtaskList(List items) => [
      for (final e in items)
        {
          "name": (e as Map)["name"] as String,
          "base": e["base"] as String,
        },
    ];

List<Map<String, String>> _parseQtaskRaw(String? raw) =>
    raw == null ? [] : _parseQtaskList(jsonDecode(raw) as List);

// Betöltés. A régi formátumokból csak a szövegsorokat vesszük át.
JournalDoc decodeJournal(String? journal, String? qtaskRaw) {
  if (journal == null) {
    return JournalDoc(
      lines: [""],
      qtask: _parseQtaskRaw(qtaskRaw),
      legacyQtask: qtaskRaw,
    );
  }
  final m = jsonDecode(journal) as Map<String, dynamic>;
  final v = m["v"];
  if (v == 2 || v == 3 || v == 4 || v == 5 || v == kJournalVersion) {
    final lines = <String>[
      for (final e in m["lines"] as List)
        if (e is String) e else (e as Map<String, dynamic>)["t"] as String,
    ];
    if (lines.isEmpty) lines.add("");
    final isNew = v == kJournalVersion;
    return JournalDoc(
      lines: lines,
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
