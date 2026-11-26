// Zene-modell. A könyvtár YouTube-videó azonosítókat tárol (Drive-on, JSON-ban);
// a hanganyag és a borító a gépen van, szinkronkor töltjük le.

class MusicTrack {
  MusicTrack({
    required this.id,
    required this.title,
    required this.videoId,
    List<String>? tags,
    this.plays = 0,
    this.added = 0,
  }) : tags = tags ?? <String>[];

  // helyi azonosító (fájlnév alapja)
  final String id;
  String title;
  // YouTube videó-azonosító (11 karakter)
  final String videoId;
  List<String> tags;
  int plays;
  // hozzáadás ideje (ms)
  final int added;

  factory MusicTrack.fromJson(Map<String, dynamic> m) => MusicTrack(
        id: m["id"] as String,
        title: m["title"] as String? ?? "",
        videoId: m["yt"] as String,
        tags: List<String>.from(m["tags"] as List? ?? const <String>[]),
        plays: m["plays"] as int? ?? 0,
        added: m["added"] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        "id": id,
        "title": title,
        "yt": videoId,
        "tags": tags,
        "plays": plays,
        "added": added,
      };
}

// YouTube-link vagy nyers videó-azonosító → videó-azonosító. Ha nem ismerhető fel, null.
String? youtubeIdFromInput(String input) {
  final s = input.trim();
  final m = RegExp(r"(?:v=|youtu\.be/|shorts/|embed/|/v/)([A-Za-z0-9_-]{11})")
          .firstMatch(s) ??
      RegExp(r"^([A-Za-z0-9_-]{11})$").firstMatch(s);
  return m?.group(1);
}
