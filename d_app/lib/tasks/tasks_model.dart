// Feladat-modell, gyors bevitel elemzése és a nézetek szűrése.
// A feladatok a Drive "D" mappájában, JSON-ban vannak (lásd tasks_store.dart).

String dateKey(DateTime d) =>
    "${d.year.toString().padLeft(4, "0")}-"
    "${d.month.toString().padLeft(2, "0")}-"
    "${d.day.toString().padLeft(2, "0")}";

String todayKey() => dateKey(DateTime.now());

String tomorrowKey() => dateKey(DateTime.now().add(const Duration(days: 1)));

// yyyy-MM-dd → dátum, hibás formátumnál null
DateTime? parseDateKey(String? k) => k == null ? null : DateTime.tryParse(k);

class TaskItem {
  TaskItem({
    required this.id,
    required this.title,
    this.due,
    this.priority = 0,
    List<String>? tags,
    this.done = false,
    this.doneAt,
    this.added = 0,
  }) : tags = tags ?? <String>[];

  final String id;
  String title;
  // határidő, yyyy-MM-dd; null = nincs
  String? due;
  // 0 nincs, 1 !, 2 !!, 3 !!!
  int priority;
  List<String> tags;
  bool done;
  // a kész jelölés ideje (ms), a Kész nézet rendezéséhez
  int? doneAt;
  // létrehozás ideje (ms)
  final int added;

  factory TaskItem.fromJson(Map<String, dynamic> m) => TaskItem(
        id: m["id"] as String,
        title: m["title"] as String? ?? "",
        due: m["due"] as String?,
        priority: m["prio"] as int? ?? 0,
        tags: List<String>.from(m["tags"] as List? ?? const <String>[]),
        done: m["done"] as bool? ?? false,
        doneAt: m["doneAt"] as int?,
        added: m["added"] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        "id": id,
        "title": title,
        "due": due,
        "prio": priority,
        "tags": tags,
        "done": done,
        "doneAt": doneAt,
        "added": added,
      };

  // lejárt: nyitott, és a határidő előbbi, mint ma
  bool get overdue {
    final d = due;
    return !done && d != null && d.compareTo(todayKey()) < 0;
  }
}

// A nézetek (felső sáv). A "Ma" a lejártakat is mutatja.
enum TaskView { today, upcoming, all, done }

extension TaskViewLabel on TaskView {
  String get label => switch (this) {
        TaskView.today => "Ma",
        TaskView.upcoming => "Közelgő",
        TaskView.all => "Mind",
        TaskView.done => "Kész",
      };

  String get emptyText => switch (this) {
        TaskView.today => "Nincs mára feladat",
        TaskView.upcoming => "Nincs közelgő feladat",
        TaskView.all => "Nincs nyitott feladat",
        TaskView.done => "Még nincs kész feladat",
      };
}

// Null határidő a lista végére kerül.
int _dueCmp(TaskItem a, TaskItem b) {
  final x = a.due, y = b.due;
  if (x == null && y == null) return 0;
  if (x == null) return 1;
  if (y == null) return -1;
  return x.compareTo(y);
}

// Kiválasztja és rendezi a nézet feladatait (opcionális címkeszűrővel).
List<TaskItem> selectTasks(Iterable<TaskItem> all, TaskView view, String? tag) {
  final today = todayKey();
  Iterable<TaskItem> list = switch (view) {
    TaskView.today => all.where(
        (t) => !t.done && t.due != null && t.due!.compareTo(today) <= 0),
    TaskView.upcoming => all.where(
        (t) => !t.done && t.due != null && t.due!.compareTo(today) > 0),
    TaskView.all => all.where((t) => !t.done),
    TaskView.done => all.where((t) => t.done),
  };
  if (tag != null) list = list.where((t) => t.tags.contains(tag));
  final out = list.toList();
  switch (view) {
    case TaskView.today:
    case TaskView.all:
      out.sort((a, b) {
        final p = b.priority.compareTo(a.priority);
        if (p != 0) return p;
        final d = _dueCmp(a, b);
        return d != 0 ? d : a.added.compareTo(b.added);
      });
    case TaskView.upcoming:
      out.sort((a, b) {
        final d = _dueCmp(a, b);
        return d != 0 ? d : b.priority.compareTo(a.priority);
      });
    case TaskView.done:
      out.sort((a, b) => (b.doneAt ?? 0).compareTo(a.doneAt ?? 0));
  }
  return out;
}

// Gyors bevitel: "Vásárolni #otthon !! @holnap"
//   #címke      címke (több is lehet)
//   !  !!  !!!  prioritás
//   @ma  @holnap  @2026-12-05   határidő
// Minden más szó a címbe kerül.
class QuickInput {
  const QuickInput({
    required this.title,
    this.tags = const [],
    this.priority = 0,
    this.due,
  });

  final String title;
  final List<String> tags;
  final int priority;
  final String? due;
}

final _prioRe = RegExp(r"^!{1,3}$");
final _dateRe = RegExp(r"^\d{4}-\d{2}-\d{2}$");

QuickInput parseQuickInput(String raw) {
  final tags = <String>{};
  final words = <String>[];
  var prio = 0;
  String? due;
  for (final w in raw.trim().split(RegExp(r"\s+"))) {
    if (w.isEmpty) continue;
    final lw = w.toLowerCase();
    if (lw.length > 1 && lw.startsWith("#")) {
      tags.add(lw.substring(1));
    } else if (_prioRe.hasMatch(w)) {
      prio = w.length;
    } else if (lw == "@ma") {
      due = todayKey();
    } else if (lw == "@holnap") {
      due = tomorrowKey();
    } else if (lw.startsWith("@") && _dateRe.hasMatch(w.substring(1))) {
      due = w.substring(1);
    } else {
      words.add(w);
    }
  }
  return QuickInput(
    title: words.join(" "),
    tags: tags.toList(),
    priority: prio,
    due: due,
  );
}
