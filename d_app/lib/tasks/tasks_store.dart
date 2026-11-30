import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";

import "../cloud/drive_client.dart";
import "../storage_paths.dart";
import "tasks_model.dart";

// A feladatok betöltése, mentése (Drive) és a törlés visszavonása.
// Asztali és mobil nézet ugyanezt a példányt használja (kTasks).
class TasksStore extends ChangeNotifier {
  final List<TaskItem> items = [];
  DriveClient? _drive;
  bool loaded = false;
  String? error;
  Timer? _saveTimer;
  Future<void>? _loadFuture;
  int _seq = 0;
  // az utolsó törölt feladat és helye, a visszavonáshoz
  ({TaskItem task, int index})? _removed;

  // Egyszer tölt be; hiba esetén a következő híváskor újrapróbálja.
  Future<void> open(DriveClient drive) {
    _drive = drive;
    return _loadFuture ??= _load();
  }

  Future<void> _load() async {
    try {
      final raw = await _drive!.read(kTasksPath);
      items.clear();
      if (raw != null && raw.trim().isNotEmpty) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        for (final e in (m["items"] as List? ?? const [])) {
          items.add(TaskItem.fromJson(e as Map<String, dynamic>));
        }
      }
      loaded = true;
      error = null;
    } catch (e) {
      error = "A feladatok nem tölthetők be: $e";
      _loadFuture = null;
    }
    notifyListeners();
  }

  // minden címke, ábécé szerint
  List<String> get allTags {
    final s = <String>{};
    for (final t in items) {
      s.addAll(t.tags);
    }
    return s.toList()..sort();
  }

  int get openCount => items.where((t) => !t.done).length;

  String _newId() =>
      "${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${(_seq++).toRadixString(36)}";

  void add({
    required String title,
    String? due,
    int priority = 0,
    List<String> tags = const [],
  }) {
    items.add(TaskItem(
      id: _newId(),
      title: title,
      due: due,
      priority: priority,
      tags: [...tags],
      added: DateTime.now().millisecondsSinceEpoch,
    ));
    _changed();
  }

  void toggle(TaskItem t) {
    t.done = !t.done;
    t.doneAt = t.done ? DateTime.now().millisecondsSinceEpoch : null;
    _changed();
  }

  void edit(
    TaskItem t, {
    required String title,
    required String? due,
    required int priority,
    required List<String> tags,
  }) {
    t.title = title;
    t.due = due;
    t.priority = priority;
    t.tags = [...tags];
    _changed();
  }

  void remove(TaskItem t) {
    final i = items.indexOf(t);
    if (i < 0) return;
    items.removeAt(i);
    _removed = (task: t, index: i);
    _changed();
  }

  bool get canUndo => _removed != null;

  void undoRemove() {
    final r = _removed;
    if (r == null) return;
    final at = r.index > items.length ? items.length : r.index;
    items.insert(at, r.task);
    _removed = null;
    _changed();
  }

  // minden változás után 1 másodperccel mentünk
  void _changed() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), flush);
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final d = _drive;
    if (d == null || !loaded) return;
    try {
      await d.write(
        kTasksPath,
        jsonEncode({
          "v": 1,
          "items": [for (final t in items) t.toJson()],
        }),
      );
      error = null;
    } catch (e) {
      error = "Mentés sikertelen: $e";
    }
    notifyListeners();
  }
}

final TasksStore kTasks = TasksStore();
