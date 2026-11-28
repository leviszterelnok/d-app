import "dart:math";

// Munkamenetek: 40 perc változtatás nélküli szünet után új munkamenet indul,
// és egy munkamenet legfeljebb 2 óra.
const int kSessionGapMinutes = 40;
const int kSessionMaxMinutes = 120;

// Egy módosítás: melyik munkamenetben, és mi volt előtte.
// b == null: a sor üres volt (hozzáadás, "+").
class HistChange {
  const HistChange(this.s, this.b);

  final String s;
  final String? b;

  Map<String, dynamic> toJson() => {"s": s, "b": b};

  factory HistChange.fromJson(Map m) =>
      HistChange(m["s"] as String, m["b"] as String?);
}

// Törölt sor: a szövege, a szekció-jelölése és az előzményei.
class HistDeletion {
  const HistDeletion(this.s, this.t, this.sec, this.h);

  final String s; // a törlés munkamenete
  final String t; // a törölt sor szövege
  final bool sec;
  final List<HistChange> h;

  Map<String, dynamic> toJson() => {
        "s": s,
        "t": t,
        "sec": sec,
        "h": [for (final c in h) c.toJson()],
      };

  factory HistDeletion.fromJson(Map m) => HistDeletion(
        m["s"] as String,
        m["t"] as String,
        m["sec"] == true,
        [for (final c in m["h"] as List) HistChange.fromJson(c as Map)],
      );
}

// Egy sor előzményei és elválasztói (a szövegen kívül tárolva).
class LineMeta {
  LineMeta({List<HistChange>? h, this.sess, List<HistDeletion>? gap})
      : h = h ?? <HistChange>[],
        gap = gap ?? <HistDeletion>[];

  List<HistChange> h; // a sor módosításai, időrendben
  String? sess; // munkamenet-kezdő elválasztó e sor előtt
  List<HistDeletion> gap; // e sor elé került törlések

  bool get isEmpty => h.isEmpty && sess == null && gap.isEmpty;

  Map<String, dynamic>? toJson() {
    if (isEmpty) return null;
    return {
      if (h.isNotEmpty) "h": [for (final c in h) c.toJson()],
      if (sess != null) "ses": sess,
      if (gap.isNotEmpty) "g": [for (final d in gap) d.toJson()],
    };
  }

  factory LineMeta.fromJson(Map m) => LineMeta(
        h: [
          for (final c in (m["h"] as List? ?? const [])) HistChange.fromJson(c as Map)
        ],
        sess: m["ses"] as String?,
        gap: [
          for (final d in (m["g"] as List? ?? const [])) HistDeletion.fromJson(d as Map)
        ],
      );
}

class HistSession {
  HistSession(this.id, this.start);

  final String id;
  final DateTime start;
}

// A napló előzményei. A sorokkal párhuzamos `meta` lista; a mentéskor
// a mentett és az új szöveg különbségéből épül.
class JournalHistory {
  JournalHistory(); // alapkonstruktor (a fromJson mellett is kell)

  int _loadedCount = 0; // a betöltéskor meglévő munkamenetek száma

  // Az ebben a futásban létrejött munkamenet: ennek változásai nem látszanak.
  bool isRunSession(String id) {
    final i = sessions.indexWhere((s) => s.id == id);
    return i >= _loadedCount;
  }

  // A futás előtti változások száma a sor előzményei elején.
  int olderCount(List<HistChange> h) {
    var n = 0;
    while (n < h.length && !isRunSession(h[n].s)) {
      n++;
    }
    return n;
  }

  final List<HistSession> sessions = [];
  DateTime? lastChange;
  List<LineMeta> meta = [LineMeta()];
  List<HistDeletion> tail = []; // a fájl végén törölt sorok
  List<String> _texts = [""]; // az utoljára mentett szöveg
  List<bool> _secs = [false];

  // Az utolsó munkamenet kezdősora (relatív számozás alapja). Elválasztó nélkül 0.
  int get lastSessionRow {
    for (var i = meta.length - 1; i >= 0; i--) {
      if (meta[i].sess != null) return i;
    }
    return 0;
  }

  LineMeta metaAt(int i) => i >= 0 && i < meta.length ? meta[i] : LineMeta();

  DateTime? sessionStart(String id) {
    for (final s in sessions) {
      if (s.id == id) return s.start;
    }
    return null;
  }

  factory JournalHistory.fromJson(
    Map<String, dynamic> m,
    List<String> lines,
    List<bool> sec,
  ) {
    final h = JournalHistory();
    h._texts = List<String>.of(lines);
    h._secs = List<bool>.of(sec);
    final ss = m["sessions"];
    if (ss is List) {
      for (final s in ss) {
        h.sessions.add(HistSession(
          (s as Map)["id"] as String,
          DateTime.parse(s["t"] as String),
        ));
      }
    }
    if (m["last"] is String) h.lastChange = DateTime.parse(m["last"] as String);
    final ml = m["meta"];
    if (ml is List && ml.length == lines.length) {
      h.meta = [
        for (final e in ml) e == null ? LineMeta() : LineMeta.fromJson(e as Map)
      ];
    } else {
      h.meta = List<LineMeta>.generate(lines.length, (_) => LineMeta());
    }
    final t = m["tail"];
    if (t is List) {
      h.tail = [for (final d in t) HistDeletion.fromJson(d as Map)];
    }
    h._loadedCount = h.sessions.length;
    return h;
  }

  Map<String, dynamic> toJson() => {
        "sessions": [
          for (final s in sessions) {"id": s.id, "t": s.start.toIso8601String()}
        ],
        "last": lastChange?.toIso8601String(),
        "meta": [for (final m in meta) m.toJson()],
        "tail": [for (final d in tail) d.toJson()],
      };

  // Munkamenet a változáshoz: az aktuális, ha a szabályok szerint folytatódik.
  String _sessionFor(DateTime now) {
    if (sessions.isNotEmpty && lastChange != null) {
      final cur = sessions.last;
      if (now.difference(lastChange!).inMinutes < kSessionGapMinutes &&
          now.difference(cur.start).inMinutes < kSessionMaxMinutes) {
        return cur.id;
      }
    }
    var id = now.millisecondsSinceEpoch.toRadixString(36);
    while (sessions.any((s) => s.id == id)) {
      id = "${id}x";
    }
    sessions.add(HistSession(id, now));
    return id;
  }

  // A mentéskor hívódik. Összeveti a mentett szöveget az újjal, és
  // az eltérésekhez előzményt ír a munkamenet alá.
  void commit(DateTime now, List<String> lines, List<bool> sec) {
    if (_same(lines, _texts)) return;
    final before = sessions.length;
    final sid = _sessionFor(now);
    final isNew = sessions.length > before;

    final a = _texts;
    final b = lines;
    final oldMeta = meta;
    final oldSecs = _secs;
    final oldTail = tail;
    final matchA = _match(a, b);
    final newMeta = List<LineMeta>.generate(b.length, (_) => LineMeta());
    var newTail = <HistDeletion>[];
    final pendGap = <HistDeletion>[];
    String? carrySess; // elválasztó, amelynek sora törlődött
    int? firstTouch; // az első érintett sor (módosítás, hozzáadás vagy törlés helye)
    var ai = 0;
    var bi = 0;

    for (var k = 0; k <= a.length; k++) {
      if (k < a.length && matchA[k] < 0) continue;
      final j = k < a.length ? matchA[k] : b.length;
      final m = min(k - ai, j - bi);
      // módosítások: a régi és az új sor párosával
      for (var t = 0; t < m; t++) {
        final oi = ai + t;
        final ni = bi + t;
        final src = oldMeta[oi];
        newMeta[ni]
          ..h = List<HistChange>.of(src.h)
          ..sess = src.sess
          ..gap = List<HistDeletion>.of(src.gap);
        if (a[oi] != b[ni]) {
          // ugyanabban a munkamenetben több szerkesztés egy bejegyzés marad
          final sameRun = src.h.isNotEmpty && src.h.last.s == sid;
          newMeta[ni].h = sameRun
              ? List<HistChange>.of(src.h)
              : [...src.h, HistChange(sid, a[oi])];
          firstTouch ??= ni;
        }
      }
      // törölt sorok: a következő megmaradt sor elé kerülnek
      for (var oi = ai + m; oi < k; oi++) {
        final src = oldMeta[oi];
        pendGap.addAll(src.gap);
        // a sor ugyanebben a munkamenetben jött létre és tűnt el: nem hagy nyomot
        final addedNow = src.h.length == 1 &&
            src.h.first.b == null &&
            src.h.first.s == sid;
        if (!addedNow) {
          firstTouch ??= j < b.length ? j : b.length - 1;
          final sameRun = src.h.isNotEmpty && src.h.last.s == sid;
          pendGap.add(HistDeletion(
            sid,
            a[oi],
            oldSecs[oi],
            sameRun ? List<HistChange>.of(src.h) : [...src.h, HistChange(sid, a[oi])],
          ));
        }
        carrySess ??= src.sess;
      }
      // hozzáadott sorok
      for (var ni = bi + m; ni < j; ni++) {
        newMeta[ni].h = [HistChange(sid, null)];
        firstTouch ??= ni;
      }
      if (k < a.length) {
        // megmaradt sor: a saját elválasztója és törlései + a gyűjtött törlések
        final src = oldMeta[k];
        newMeta[j]
          ..h = List<HistChange>.of(src.h)
          ..sess ??= src.sess
          ..gap = [...pendGap, ...src.gap];
        pendGap.clear();
        if (carrySess != null && newMeta[j].sess == null) {
          newMeta[j].sess = carrySess;
        }
        carrySess = null;
      } else {
        newTail = [...pendGap, ...oldTail];
        pendGap.clear();
      }
      ai = k < a.length ? k + 1 : k;
      bi = j < b.length ? j + 1 : j;
    }

    // új munkamenet: elválasztó az első változott sor elé
    if (isNew && newMeta.isNotEmpty) {
      var first = firstTouch ?? newMeta.indexWhere((n) => n.h.isNotEmpty);
      if (first < 0) first = 0;
      if (first >= newMeta.length) first = newMeta.length - 1;
      var place = -1;
      for (var i = first; i < newMeta.length; i++) {
        if (newMeta[i].sess == null) {
          place = i;
          break;
        }
      }
      if (place < 0) {
        for (var i = first; i >= 0; i--) {
          if (newMeta[i].sess == null) {
            place = i;
            break;
          }
        }
      }
      if (place >= 0) newMeta[place].sess = sid;
    }

    meta = newMeta;
    tail = newTail;
    _texts = List<String>.of(b);
    _secs = List<bool>.of(sec);
    lastChange = now;
  }

  static bool _same(List<String> x, List<String> y) {
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }

  // Régi sor → új sor párosítás (LCS). Visszaadja: a régi sorhoz tartozó
  // új sor indexe, vagy -1, ha a sor törlődött.
  static List<int> _match(List<String> a, List<String> b) {
    final res = List<int>.filled(a.length, -1);
    var pre = 0;
    while (pre < a.length && pre < b.length && a[pre] == b[pre]) {
      res[pre] = pre;
      pre++;
    }
    var suf = 0;
    while (suf < a.length - pre &&
        suf < b.length - pre &&
        a[a.length - 1 - suf] == b[b.length - 1 - suf]) {
      res[a.length - 1 - suf] = b.length - 1 - suf;
      suf++;
    }
    final n = a.length - pre - suf;
    final m = b.length - pre - suf;
    // túl nagy középső rész: a különbséget nem keressük, a sorok cserélődnek
    if (n == 0 || m == 0 || n * m > 1000000) return res;
    final dp = List<List<int>>.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        dp[i][j] = a[pre + i] == b[pre + j]
            ? dp[i + 1][j + 1] + 1
            : max(dp[i + 1][j], dp[i][j + 1]);
      }
    }
    var i = 0;
    var j = 0;
    while (i < n && j < m) {
      if (a[pre + i] == b[pre + j]) {
        res[pre + i] = pre + j;
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return res;
  }
}

// Dátum a munkamenet-elválasztóhoz: 2026.11.28. 02:50
String fmtStamp(DateTime d) {
  String two(int v) => v.toString().padLeft(2, "0");
  return "${d.year}.${two(d.month)}.${two(d.day)}. ${two(d.hour)}:${two(d.minute)}";
}
