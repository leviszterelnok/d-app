// Zene-modell. A Drive-on csak a linkek (fájl-azonosítók) vannak; a letöltött
// hangfájl a gépen, a Drive-ról szinkronizálva.

class MusicTrack {
  MusicTrack({
    required this.id,
    required this.title,
    required this.audioId,
    this.coverId,
    List<String>? tags,
    this.plays = 0,
    this.added = 0,
  }) : tags = tags ?? <String>[];

  // helyi azonosító (fájlnév alapja)
  final String id;
  String title;
  // Drive fájl-azonosító a hanganyaghoz
  final String audioId;
  // Drive fájl-azonosító a borítóhoz (opcionális)
  String? coverId;
  List<String> tags;
  int plays;
  // hozzáadás ideje (ms)
  final int added;

  factory MusicTrack.fromJson(Map<String, dynamic> m) => MusicTrack(
        id: m["id"] as String,
        title: m["title"] as String? ?? "",
        audioId: m["audio"] as String,
        coverId: m["cover"] as String?,
        tags: List<String>.from(m["tags"] as List? ?? const <String>[]),
        plays: m["plays"] as int? ?? 0,
        added: m["added"] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        "id": id,
        "title": title,
        "audio": audioId,
        if (coverId != null) "cover": coverId,
        "tags": tags,
        "plays": plays,
        "added": added,
      };
}

// Drive-link vagy nyers azonosító → fájl-azonosító. Ha nem ismerhető fel, null.
String? driveIdFromInput(String input) {
  final s = input.trim();
  final m = RegExp(r"/d/([A-Za-z0-9_-]+)").firstMatch(s) ??
      RegExp(r"[?&]id=([A-Za-z0-9_-]+)").firstMatch(s);
  if (m != null) return m.group(1);
  if (RegExp(r"^[A-Za-z0-9_-]{10,}$").hasMatch(s)) return s;
  return null;
}
