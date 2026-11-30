import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "../cloud/drive_client.dart";
import "../config.dart";
import "../ui.dart";
import "tasks_model.dart";
import "tasks_store.dart";

const _kDue = Color(0xFFE05A5A); // lejárt határidő
const _kPrio = [Colors.transparent, Color(0xFFE0B84C), Color(0xFFE8855A), Color(0xFFE05A5A)];

// A Feladatok oldal: nézetek (Ma / Közelgő / Mind / Kész), címkeszűrő, gyors bevitel,
// lista. Asztalon és mobilon ugyanaz; billentyűkkel is kezelhető.
class TasksPage extends StatefulWidget {
  const TasksPage({super.key, required this.drive, this.topInset = 16});

  final DriveClient drive;
  // felső térköz (mobilon a menü gomb miatt)
  final double topInset;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  final FocusNode _node = FocusNode(debugLabel: "tasks");
  final FocusNode _addNode = FocusNode(debugLabel: "tasks-add");
  final TextEditingController _add = TextEditingController();
  TaskView _view = TaskView.today;
  String? _tag;
  int _sel = 0;

  @override
  void initState() {
    super.initState();
    kTasks.open(widget.drive);
  }

  @override
  void dispose() {
    _node.dispose();
    _addNode.dispose();
    _add.dispose();
    super.dispose();
  }

  // ---- állapot ----

  String? get _activeTag => kTasks.allTags.contains(_tag) ? _tag : null;

  List<TaskItem> _visible() => selectTasks(kTasks.items, _view, _activeTag);

  int _selIndex(int n) => n == 0 ? 0 : (_sel >= n ? n - 1 : _sel);

  void _setView(TaskView v) => setState(() {
        _view = v;
        _sel = 0;
      });

  void _moveView(int dir) {
    final all = TaskView.values;
    _setView(all[(all.indexOf(_view) + dir + all.length) % all.length]);
  }

  // Gyors bevitel. Ma-nézetben a határidő alapból ma, aktív címkeszűrőnél
  // a címke alapból a szűrt címke.
  void _addFromInput() {
    final q = parseQuickInput(_add.text);
    if (q.title.isEmpty) return;
    var due = q.due;
    if (due == null && _view == TaskView.today) due = todayKey();
    var tags = q.tags;
    final tag = _activeTag;
    if (tags.isEmpty && tag != null) tags = [tag];
    kTasks.add(title: q.title, due: due, priority: q.priority, tags: tags);
    _add.clear();
  }

  void _delete(TaskItem t) {
    kTasks.remove(t);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text("Feladat törölve"),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(label: "Visszavonás", onPressed: kTasks.undoRemove),
      ));
  }

  void _edit(TaskItem t) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditSheet(task: t, onDelete: () => _delete(t)),
    );
  }

  // ---- billentyűk (asztal) ----

  // igaz, ha egy szövegmező (gyors bevitel, szerkesztő) a fókuszban van
  bool _typing() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null && ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (_typing()) {
      if (k == LogicalKeyboardKey.escape) {
        _node.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final hk = HardwareKeyboard.instance;
    if (hk.isControlPressed || hk.isAltPressed || hk.isMetaPressed) {
      return KeyEventResult.ignored;
    }

    final list = _visible();
    final n = list.length;
    final cur = _selIndex(n);
    final current = n == 0 ? null : list[cur];

    if (k == LogicalKeyboardKey.keyJ || k == LogicalKeyboardKey.arrowDown) {
      if (n > 0) setState(() => _sel = (cur + 1) % n);
    } else if (k == LogicalKeyboardKey.keyK || k == LogicalKeyboardKey.arrowUp) {
      if (n > 0) setState(() => _sel = (cur - 1 + n) % n);
    } else if (k == LogicalKeyboardKey.keyH || k == LogicalKeyboardKey.arrowLeft) {
      _moveView(-1);
    } else if (k == LogicalKeyboardKey.keyL || k == LogicalKeyboardKey.arrowRight) {
      _moveView(1);
    } else if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyX) {
      if (current != null) kTasks.toggle(current);
    } else if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.keyE) {
      if (current != null) _edit(current);
    } else if (k == LogicalKeyboardKey.keyD ||
        k == LogicalKeyboardKey.delete ||
        k == LogicalKeyboardKey.backspace) {
      if (current != null) _delete(current);
    } else if (k == LogicalKeyboardKey.keyU) {
      kTasks.undoRemove();
    } else if (k == LogicalKeyboardKey.keyN || k == LogicalKeyboardKey.keyI) {
      _addNode.requestFocus();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---- megjelenítés ----

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _node,
      onKeyEvent: _onKey,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            // a lap bármelyik pontjára kattintva a billentyűk ide érkeznek
            onPointerDown: (_) {
              if (!_typing()) _node.requestFocus();
            },
            child: ListenableBuilder(
              listenable: kTasks,
              builder: (context, _) {
                if (!kTasks.loaded) {
                  return kTasks.error == null
                      ? const Center(child: CircularProgressIndicator())
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(kTasks.error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: cs.error)),
                          ),
                        );
                }
                final list = _visible();
                final sel = _selIndex(list.length);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(20, widget.topInset, 20, 0),
                      child: _header(cs),
                    ),
                    _viewRow(cs),
                    if (kTasks.allTags.isNotEmpty) _tagRow(cs),
                    _addField(cs),
                    if (kTasks.error != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                        child: Text(kTasks.error!,
                            style: TextStyle(color: cs.error, fontSize: 12)),
                      ),
                    Expanded(
                      child: list.isEmpty
                          ? _empty(cs)
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                              itemCount: list.length,
                              itemBuilder: (_, i) => _row(cs, list[i], i, i == sel),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(ColorScheme cs) => Row(
        children: [
          const Text("Feladatok",
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          const Spacer(),
          Text("${kTasks.openCount} nyitott",
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        ],
      );

  Widget _viewRow(ColorScheme cs) => SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          children: [
            for (final v in TaskView.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _pill(
                  cs,
                  "${v.label}  ${selectTasks(kTasks.items, v, null).length}",
                  selected: v == _view,
                  onTap: () => _setView(v),
                ),
              ),
          ],
        ),
      );

  Widget _tagRow(ColorScheme cs) => SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          children: [
            for (final g in kTasks.allTags)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _pill(
                  cs,
                  "#$g",
                  selected: _activeTag == g,
                  onTap: () => setState(() {
                    _tag = _activeTag == g ? null : g;
                    _sel = 0;
                  }),
                ),
              ),
          ],
        ),
      );

  Widget _addField(ColorScheme cs) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: TextField(
          controller: _add,
          focusNode: _addNode,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _addFromInput(),
          decoration: fieldDecoration(cs,
              hint: "Új feladat  (#címke, !, @ma, @holnap)"),
        ),
      );

  Widget _empty(ColorScheme cs) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checklist_rounded,
                size: 40, color: cs.onSurfaceVariant.withValues(alpha: 0.45)),
            const SizedBox(height: 10),
            Text(_view.emptyText, style: TextStyle(color: cs.onSurfaceVariant)),
          ],
        ),
      );

  Widget _row(ColorScheme cs, TaskItem t, int index, bool sel) {
    final meta = <Widget>[];
    final d = t.due;
    if (d != null) {
      final label = d == todayKey()
          ? "Ma"
          : d == tomorrowKey()
              ? "Holnap"
              : d;
      meta.add(_metaText(
        Icons.event_outlined,
        t.overdue ? "$label · lejárt" : label,
        t.overdue ? _kDue : cs.onSurfaceVariant,
      ));
    }
    for (final g in t.tags) {
      meta.add(Text("#$g",
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Dismissible(
        key: ValueKey(t.id),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => _delete(t),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 22),
          decoration: BoxDecoration(
            color: cs.errorContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(Icons.delete_outline, color: cs.onErrorContainer),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              setState(() => _sel = index);
              _node.requestFocus();
              _edit(t);
            },
            child: Ink(
              decoration: sel
                  ? selectedTileDecoration(radius: 14)
                  : surfaceDecoration(cs, shadow: false, radius: 14),
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              child: Row(
                children: [
                  _check(cs, t),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            decoration: t.done ? TextDecoration.lineThrough : null,
                            color: t.done ? cs.onSurfaceVariant : cs.onSurface,
                          ),
                        ),
                        if (meta.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(spacing: 10, runSpacing: 2, children: meta),
                          ),
                      ],
                    ),
                  ),
                  if (t.priority > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        List.filled(t.priority, "!").join(),
                        style: TextStyle(
                          color: _kPrio[t.priority],
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // kör alakú jelölő: koppintásra kész / nyitott
  Widget _check(ColorScheme cs, TaskItem t) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => kTasks.toggle(t),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.done ? kAccent : Colors.transparent,
              border: Border.all(
                color: t.done ? kAccent : cs.outline,
                width: 1.8,
              ),
            ),
            child: t.done
                ? const Icon(Icons.check, size: 15, color: Colors.black)
                : null,
          ),
        ),
      );

  Widget _metaText(IconData icon, String label, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 3),
          Text(label, style: TextStyle(fontSize: 12.5, color: color)),
        ],
      );
}

// Egy "pirula" gomb: a nézetsávon, címkéknél és a szerkesztőben.
Widget _pill(
  ColorScheme cs,
  String label, {
  required bool selected,
  required VoidCallback onTap,
  IconData? icon,
}) =>
    Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Ink(
          decoration: selected
              ? selectedTileDecoration(radius: 12)
              : BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon,
                    size: 16, color: selected ? kAccent : cs.onSurfaceVariant),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? kAccent : cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );

// Szerkesztő lap: cím, határidő, prioritás, címkék. Törlés és mentés.
class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.task, required this.onDelete});

  final TaskItem task;
  final VoidCallback onDelete;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final TextEditingController _title =
      TextEditingController(text: widget.task.title);
  late final TextEditingController _tags = TextEditingController(
      text: widget.task.tags.map((g) => "#$g").join(" "));
  late String? _due = widget.task.due;
  late int _prio = widget.task.priority;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = parseDateKey(_due) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _due = dateKey(picked));
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = "A cím nem lehet üres");
      return;
    }
    final tags = _tags.text
        .split(RegExp(r"\s+"))
        .map((w) => w.replaceAll("#", "").trim().toLowerCase())
        .where((w) => w.isNotEmpty)
        .toSet()
        .toList();
    kTasks.edit(
      widget.task,
      title: title,
      due: _due,
      priority: _prio,
      tags: tags,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final today = todayKey();
    final tomorrow = tomorrowKey();
    final custom = _due != null && _due != today && _due != tomorrow;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        decoration: surfaceDecoration(cs, color: cs.surfaceContainerHigh, radius: 24),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: GrabHandle()),
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: fieldDecoration(cs, label: "Cím", error: _error),
              ),
              const SizedBox(height: 16),
              _label(cs, "Határidő"),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(cs, "Nincs", selected: _due == null,
                      onTap: () => setState(() => _due = null)),
                  _pill(cs, "Ma", selected: _due == today,
                      onTap: () => setState(() => _due = today)),
                  _pill(cs, "Holnap", selected: _due == tomorrow,
                      onTap: () => setState(() => _due = tomorrow)),
                  _pill(cs, custom ? _due! : "Dátum…",
                      selected: custom,
                      icon: Icons.calendar_today_outlined,
                      onTap: _pickDate),
                ],
              ),
              const SizedBox(height: 16),
              _label(cs, "Prioritás"),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var p = 0; p <= 3; p++)
                    _pill(
                      cs,
                      p == 0 ? "Nincs" : List.filled(p, "!").join(),
                      selected: _prio == p,
                      onTap: () => setState(() => _prio = p),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _tags,
                decoration: fieldDecoration(cs, label: "Címkék", hint: "#munka #otthon"),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onDelete();
                    },
                    icon: Icon(Icons.delete_outline, color: cs.error),
                    label: Text("Törlés", style: TextStyle(color: cs.error)),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: kAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text("Mentés"),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(ColorScheme cs, String text) => Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w600,
          color: cs.onSurfaceVariant,
        ),
      );
}
