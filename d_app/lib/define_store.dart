import "dart:convert";

import "package:flutter/foundation.dart";

// A define egy hivatkozás a főnaplóra: nem másolja a szöveget, csak megjelöli,
// mely sorok tartoznak hozzá. A jelölés a naplósorokhoz kötött rész-azonosító
// (a napló "def" listája), maga a nyilvántartás (path, szín, tagek) itt van.
//
// - Egy define több részből (DefinePart) állhat; a lista define (a path
//   `/`-re végződik) ilyenkor új rész hozzáadását jelenti.
// - A tagek részenként vannak, a szín define-onként.

const List<int> kDefineColors = [
  0xFF4CAF50,
  0xFF2196F3,
  0xFFFF9800,
  0xFFE91E63,
  0xFF9C27B0,
  0xFF00BCD4,
  0xFFFFEB3B,
  0xFFF44336,
];

int _idCounter = 0;
String newDefineId(String prefix) =>
    "$prefix${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}"
    "${(_idCounter++).toRadixString(36)}";

class DefinePart {
  DefinePart(this.id, [List<String>? tags]) : tags = tags ?? [];

  final String id;
  final List<String> tags;
}

class DefineItem {
  DefineItem({
    required this.id,
    required this.path,
    required this.isList,
    required this.color,
    required this.parts,
  });

  final String id;
  String path; // pl. "Projects/D_app/vmi" (a végén nincs /)
  bool isList;
  int color;
  final List<DefinePart> parts;

  String get name =>
      path.contains("/") ? path.substring(path.lastIndexOf("/") + 1) : path;
  String get folder =>
      path.contains("/") ? path.substring(0, path.lastIndexOf("/")) : "";
}

// a létrehozó ablak eredménye
class DefineRequest {
  const DefineRequest({
    required this.path,
    required this.isList,
    required this.color,
    required this.tags,
  });

  final String path;
  final bool isList;
  final int color;
  final List<String> tags;
}

// "A / B//C /" -> ("A/B/C", true); a végi / lista define-t jelent
(String, bool) normalizePath(String raw) {
  final isList = raw.trim().endsWith("/");
  final segs = raw
      .split("/")
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  return (segs.join("/"), isList);
}

// Egy rész sorainak összefüggő szakaszai (kezdet, vég: kizáró).
List<(int, int)> runsForPart(List<String> def, String partId) {
  final out = <(int, int)>[];
  var i = 0;
  while (i < def.length) {
    if (def[i] != partId) {
      i++;
      continue;
    }
    var j = i;
    while (j + 1 < def.length && def[j + 1] == partId) {
      j++;
    }
    out.add((i, j + 1));
    i = j + 1;
  }
  return out;
}

// Fuzzy találati pontszám: minél nagyobb, annál jobban illik.
double fuzzyScore(String tag, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return 0;
  final t = tag.toLowerCase();
  if (t == q) return 1000;
  if (t.startsWith(q)) return 800 - t.length * 0.1;
  final at = t.indexOf(q);
  if (at >= 0) return 600 - at - t.length * 0.1;
  // részsorozat: a betűk sorrendben megvannak, kis hézagokkal
  var ti = 0;
  var gaps = 0;
  var last = -1;
  for (final ch in q.split("")) {
    final f = t.indexOf(ch, ti);
    if (f < 0) {
      // nincs találat: a közös betűk száma szerint rangsorolunk
      final common = q.split("").where(t.contains).length;
      return -1000 + common.toDouble();
    }
    if (last >= 0) gaps += f - last - 1;
    last = f;
    ti = f + 1;
  }
  return 300 - gaps - t.length * 0.1;
}

class DefineStore extends ChangeNotifier {
  final List<DefineItem> items = [];
  final Set<String> tags = {};

  DefineItem? byPath(String path) {
    for (final e in items) {
      if (e.path == path) return e;
    }
    return null;
  }

  DefineItem? byId(String id) {
    for (final e in items) {
      if (e.id == id) return e;
    }
    return null;
  }

  DefineItem? byPart(String partId) {
    if (partId.isEmpty) return null;
    for (final e in items) {
      for (final p in e.parts) {
        if (p.id == partId) return e;
      }
    }
    return null;
  }

  // Új define, vagy új rész egy meglévőhöz. `added`: meglévőhöz adtunk.
  ({DefineItem item, DefinePart part, bool added}) apply(DefineRequest r) {
    final part = DefinePart(newDefineId("p"), List.of(r.tags));
    tags.addAll(r.tags);
    final existing = byPath(r.path);
    if (existing != null) {
      existing.parts.add(part);
      notifyListeners();
      return (item: existing, part: part, added: true);
    }
    final item = DefineItem(
      id: newDefineId("d"),
      path: r.path,
      isList: r.isList,
      color: r.color,
      parts: [part],
    );
    items.add(item);
    notifyListeners();
    return (item: item, part: part, added: false);
  }

  void remove(DefineItem item) {
    items.remove(item);
    notifyListeners();
  }

  void addTag(String t) {
    tags.add(t);
    notifyListeners();
  }

  void changed() => notifyListeners();

  String toJson() => jsonEncode({
        "items": [
          for (final e in items)
            {
              "id": e.id,
              "path": e.path,
              "list": e.isList,
              "color": e.color,
              "parts": [
                for (final p in e.parts) {"id": p.id, "tags": p.tags},
              ],
            },
        ],
        "tags": tags.toList()..sort(),
      });

  void loadJson(String s) {
    final m = jsonDecode(s) as Map<String, dynamic>;
    items.clear();
    tags.clear();
    for (final e in (m["items"] as List? ?? const [])) {
      items.add(DefineItem(
        id: e["id"] as String,
        path: e["path"] as String,
        isList: e["list"] as bool? ?? false,
        color: e["color"] as int? ?? kDefineColors[0],
        parts: [
          for (final p in (e["parts"] as List? ?? const []))
            DefinePart(
              p["id"] as String,
              List<String>.from(p["tags"] as List? ?? const []),
            ),
        ],
      ));
    }
    tags.addAll(List<String>.from(m["tags"] as List? ?? const []));
    for (final e in items) {
      tags.addAll(e.parts.expand((p) => p.tags));
    }
  }
}
