import "dart:math" as math;

import "package:flutter/material.dart";

import "config.dart";
import "define_store.dart";
import "ui.dart";

// A define rendszer felülete mobilon: szekció-vezérlő, jelölő rajzoló, szín- és
// tagválasztó, létrehozó ablak, oldalsáv (fa) és a define önálló nézete.

const TextStyle kEditorTextStyle = TextStyle(fontSize: 16, height: 1.5);

// A szekció-jelölők a szövegen kívül vannak, ezért a stílust a vezérlő
// rajzolja ki. A szöveg nem változik, így a kurzor pozíciója stabil marad.
class SectionController extends TextEditingController {
  List<bool> sec = [false];
  Color secColor = Colors.white;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final lines = text.split("\n");
    final children = <TextSpan>[];
    for (var i = 0; i < lines.length; i++) {
      var st = style ?? kEditorTextStyle;
      if (i < sec.length && sec[i]) {
        st = st.copyWith(
            fontWeight: FontWeight.w700, fontSize: 20, color: secColor);
      }
      final t = i < lines.length - 1 ? "${lines[i]}\n" : lines[i];
      children.add(TextSpan(text: t, style: st));
    }
    return TextSpan(style: style ?? kEditorTextStyle, children: children);
  }
}

// ---- jelölés a naplóban ----
// Többsoros tartomány: szaggatott vonal balra, a kezdő karakter fölött és a záró
// karakter alatt egy-egy pötty. Egysoros tartomány: aláhúzás a tartomány színével.

class DefineMark {
  const DefineMark(this.boxes, this.color);

  final List<Rect> boxes; // a tartomány sorainak dobozai (a rajzoló terében)
  final Color color;
}

class DefinePainter extends CustomPainter {
  const DefinePainter(this.marks);

  final List<DefineMark> marks;

  void _dashed(Canvas c, double x, double y0, double y1, Paint p) {
    const on = 5.0;
    const off = 4.0;
    var y = y0;
    while (y < y1) {
      c.drawLine(Offset(x, y), Offset(x, math.min(y + on, y1)), p);
      y += on + off;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in marks) {
      if (m.boxes.isEmpty) continue;
      final first = m.boxes.first;
      final last = m.boxes.last;
      var left = first.left;
      var right = first.right;
      var top = first.top;
      var bottom = first.bottom;
      for (final b in m.boxes) {
        left = math.min(left, b.left);
        right = math.max(right, b.right);
        top = math.min(top, b.top);
        bottom = math.max(bottom, b.bottom);
      }
      final single = m.boxes.every((b) => (b.top - first.top).abs() < 2);
      final paint = Paint()
        ..color = m.color
        ..strokeWidth = single ? 2.5 : 2.2
        ..strokeCap = StrokeCap.round;
      if (single) {
        final y = bottom - 2;
        canvas.drawLine(Offset(left, y), Offset(right, y), paint);
      } else {
        _dashed(canvas, 7, top + 2, bottom - 2, paint);
        final dot = Paint()..color = m.color;
        canvas.drawCircle(Offset(first.left, first.top + 3), 3.5, dot);
        canvas.drawCircle(Offset(last.right, last.bottom - 3), 3.5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(DefinePainter old) => true;
}

// ---- szín: előre megadott + szabad (teljes színválasztó) ----

class ColorPickerRow extends StatelessWidget {
  const ColorPickerRow({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final custom = !kDefineColors.contains(value);
    Widget ring({required bool selected, required Widget child, VoidCallback? onTap}) =>
        GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
            child: child,
          ),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in kDefineColors)
          ring(
            selected: c == value,
            onTap: () => onChanged(c),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(c),
                shape: BoxShape.circle,
                boxShadow: softShadow(blur: 8, dy: 2, alpha: 0.35),
              ),
            ),
          ),
        // szabad szín: a választó megnyitása
        ring(
          selected: custom,
          onTap: () async {
            final c = await showColorPickerDialog(context, value);
            if (c != null) onChanged(c);
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: custom
                  ? null
                  : const SweepGradient(colors: [
                      Color(0xFFFF0000),
                      Color(0xFFFFFF00),
                      Color(0xFF00FF00),
                      Color(0xFF00FFFF),
                      Color(0xFF0000FF),
                      Color(0xFFFF00FF),
                      Color(0xFFFF0000),
                    ]),
              color: custom ? Color(value) : null,
            ),
            child: custom
                ? null
                : const Icon(Icons.add, size: 16, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

// ---- tagek ----

Widget _tagChip(
  BuildContext context,
  String label, {
  required bool selected,
  VoidCallback? onTap,
  VoidCallback? onRemove,
}) {
  final cs = Theme.of(context).colorScheme;
  return Material(
    color: selected
        ? kAccent.withValues(alpha: 0.18)
        : cs.surfaceContainerHighest,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(
        color: selected
            ? kAccent.withValues(alpha: 0.5)
            : Colors.white.withValues(alpha: 0.08),
      ),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(10, 5, onRemove != null ? 5 : 10, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // egy sorban marad: ha túl hosszú, levágjuk
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            if (onRemove != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.close, size: 14),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

// szaggatott keretű „hozzáadás” gomb a tagek sorában
Widget _addChip(BuildContext context, String label, VoidCallback onTap) {
  final cs = Theme.of(context).colorScheme;
  return Material(
    color: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 15, color: cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    ),
  );
}

// A hozzáadott tagek (törölhetők), „Megadás” gomb; megnyitva fent a keresőmező,
// alatta az összes tag fuzzy rangsorban. Új tag a mező melletti ikonnal.
class TagEditor extends StatefulWidget {
  const TagEditor({
    super.key,
    required this.selected,
    required this.all,
    required this.onAdd,
    required this.onRemove,
    required this.onCreate,
  });

  final List<String> selected;
  final Set<String> all;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;
  final ValueChanged<String> onCreate;

  @override
  State<TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<TagEditor> {
  bool _open = false;
  final TextEditingController _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool get _canCreate {
    final t = _q.text.trim();
    return t.isNotEmpty &&
        !widget.all.any((e) => e.toLowerCase() == t.toLowerCase());
  }

  void _create() {
    final t = _q.text.trim();
    if (t.isEmpty || !_canCreate) return;
    widget.onCreate(t);
    setState(() => _q.clear());
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ranked = widget.all.toList()
      ..sort((a, b) {
        final d = fuzzyScore(b, _q.text).compareTo(fuzzyScore(a, _q.text));
        return d != 0 ? d : a.toLowerCase().compareTo(b.toLowerCase());
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final t in widget.selected)
              _tagChip(context, t,
                  selected: true, onRemove: () => widget.onRemove(t)),
            if (!_open)
              _addChip(
                context,
                widget.selected.isEmpty ? "Tagek megadása" : "Tag",
                () => setState(() => _open = true),
              ),
          ],
        ),
        if (_open) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _q,
                  autofocus: true,
                  maxLength: 24,
                  buildCounter: (_,
                          {required currentLength,
                          required isFocused,
                          maxLength}) =>
                      null,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _create(),
                  decoration: fieldDecoration(
                    cs,
                    hint: "Keresés / új tag",
                    suffix: _canCreate
                        ? IconButton(
                            tooltip: "Új tag létrehozása",
                            icon: const Icon(Icons.add_circle, color: kAccent),
                            onPressed: _create,
                          )
                        : null,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _open = false;
                  _q.clear();
                }),
                child: Text("Kész", style: TextStyle(color: cs.onSurface)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (ranked.isEmpty)
            Text("Még nincs tag",
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in ranked)
                  _tagChip(
                    context,
                    t,
                    selected: widget.selected.contains(t),
                    onTap: () => widget.selected.contains(t)
                        ? widget.onRemove(t)
                        : widget.onAdd(t),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}

// ---- létrehozó ablak (lent felugró) ----

Future<DefineRequest?> showDefineSheet(BuildContext context, DefineStore store,
    {String initialPath = ""}) {
  final cs = Theme.of(context).colorScheme;
  return showModalBottomSheet<DefineRequest>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: cs.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _DefineSheet(store: store, initialPath: initialPath),
    ),
  );
}

class _DefineSheet extends StatefulWidget {
  const _DefineSheet({required this.store, this.initialPath = ""});

  final DefineStore store;
  final String initialPath;

  @override
  State<_DefineSheet> createState() => _DefineSheetState();
}

class _DefineSheetState extends State<_DefineSheet> {
  late final TextEditingController _path =
      TextEditingController(text: widget.initialPath);
  int _color = kDefineColors[0];
  final List<String> _tags = [];
  String? _error;

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  void _submit(DefineItem? existing, String path, bool isList) {
    if (path.isEmpty) {
      setState(() => _error = "Path és név kötelező");
      return;
    }
    if (existing != null && isList && !existing.isList) {
      setState(() => _error = "Ez nem lista define, hagyd el a végi /-t");
      return;
    }
    Navigator.of(context).pop(DefineRequest(
      path: path,
      isList: existing?.isList ?? isList,
      color: existing?.color ?? _color,
      tags: List.of(_tags),
    ));
  }

  Widget _group(ColorScheme cs, String title, Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: surfaceDecoration(cs,
            color: cs.surfaceContainerLow, radius: 18, shadow: false),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(),
                style: TextStyle(
                    fontSize: 11.5,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant)),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = widget.store;
    final (path, isList) = normalizePath(_path.text);
    final existing = path.isEmpty ? null : store.byPath(path);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Center(child: GrabHandle()),
          const SizedBox(height: 16),
          const Text("Define",
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          TextField(
            controller: _path,
            autofocus: true,
            autocorrect: false,
            onChanged: (_) => setState(() => _error = null),
            decoration: fieldDecoration(
              cs,
              label: "Path és név",
              hint: "Projects/D_app/név",
              error: _error,
              helper: "A végi / listát jelent: Projects/D_app/TODO/",
            ),
          ),
          const SizedBox(height: 14),
          if (existing != null)
            _group(
              cs,
              "Meglévő define",
              Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                        color: Color(existing.color), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "A kijelölés hozzáadódik: ${existing.name}",
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            )
          else
            _group(
              cs,
              "Szín",
              ColorPickerRow(
                  value: _color, onChanged: (c) => setState(() => _color = c)),
            ),
          const SizedBox(height: 12),
          _group(
            cs,
            "Tagek",
            TagEditor(
              selected: _tags,
              all: store.tags,
              onAdd: (t) => setState(() => _tags.add(t)),
              onRemove: (t) => setState(() => _tags.remove(t)),
              onCreate: (t) {
                store.addTag(t);
                setState(() => _tags.add(t));
              },
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kAccent,
              foregroundColor: Colors.black,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () => _submit(existing, path, isList),
            child: Text(existing != null ? "Hozzáadás" : "Define",
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ],
      ),
    );
  }
}

// ---- oldalsáv: define fa + Napló gomb ----

class _Node {
  _Node(this.name, this.path);

  final String name;
  final String path;
  final Map<String, _Node> kids = {};
  DefineItem? item;
}

class DefineSidebar extends StatefulWidget {
  const DefineSidebar({
    super.key,
    required this.store,
    required this.journalActive,
    required this.activeId,
    required this.onOpenJournal,
    required this.onOpenDefine,
    required this.onMenu,
    required this.onNew,
  });

  final DefineStore store;
  final bool journalActive;
  final String? activeId;
  final VoidCallback onOpenJournal;
  final ValueChanged<DefineItem> onOpenDefine;
  final ValueChanged<DefineItem> onMenu; // hosszú nyomás
  final VoidCallback onNew; // új define a naplón kívül

  @override
  State<DefineSidebar> createState() => _DefineSidebarState();
}

class _DefineSidebarState extends State<DefineSidebar> {
  final Set<String> _collapsed = {};

  _Node _tree() {
    final root = _Node("", "");
    for (final e in widget.store.items) {
      var node = root;
      var acc = "";
      for (final seg in e.path.split("/")) {
        acc = acc.isEmpty ? seg : "$acc/$seg";
        node = node.kids.putIfAbsent(seg, () => _Node(seg, acc));
      }
      node.item = e;
    }
    return root;
  }

  void _rows(_Node n, int depth, List<Widget> out, ColorScheme cs) {
    final keys = n.kids.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    for (final k in keys) {
      final c = n.kids[k]!;
      final hasKids = c.kids.isNotEmpty;
      final open = !_collapsed.contains(c.path);
      final item = c.item;
      final active = item != null && item.id == widget.activeId;
      out.add(Padding(
        padding: EdgeInsets.fromLTRB(8 + depth * 14.0, 1, 8, 1),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (item != null) {
                widget.onOpenDefine(item);
              } else {
                setState(() =>
                    open ? _collapsed.add(c.path) : _collapsed.remove(c.path));
              }
            },
            onLongPress: item == null ? null : () => widget.onMenu(item),
            child: Ink(
              decoration: active ? selectedTileDecoration() : null,
              height: 42,
              padding: const EdgeInsets.only(right: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: hasKids
                        ? IconButton(
                            padding: EdgeInsets.zero,
                            iconSize: 20,
                            icon: Icon(
                                open ? Icons.expand_more : Icons.chevron_right,
                                color: cs.onSurfaceVariant),
                            onPressed: () => setState(() => open
                                ? _collapsed.add(c.path)
                                : _collapsed.remove(c.path)),
                          )
                        : null,
                  ),
                  if (item != null) ...[
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Color(item.color),
                        shape: BoxShape.circle,
                        boxShadow: softShadow(blur: 8, dy: 0, alpha: 0.5),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ] else ...[
                    Icon(Icons.folder_outlined,
                        size: 18, color: cs.onSurfaceVariant),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            active ? FontWeight.w600 : FontWeight.w400,
                        color: item == null ? cs.onSurfaceVariant : cs.onSurface,
                      ),
                    ),
                  ),
                  if (item != null && item.isList)
                    Icon(Icons.format_list_bulleted,
                        size: 16, color: cs.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ));
      if (hasKids && open) _rows(c, depth + 1, out, cs);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    _rows(_tree(), 0, rows, cs);
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius:
            const BorderRadius.horizontal(right: Radius.circular(26)),
        border: Border(
            right: BorderSide(color: Colors.white.withValues(alpha: 0.07))),
        boxShadow: softShadow(blur: 40, dy: 0, alpha: 0.6),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
              child: Row(
                children: [
                  Icon(Icons.account_tree_outlined,
                      size: 20, color: cs.onSurfaceVariant),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text("Define",
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    tooltip: "Új define (a naplón kívül)",
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: widget.onNew,
                  ),
                ],
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text("Még nincs define",
                          style: TextStyle(color: cs.onSurfaceVariant)))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 8),
                      children: rows),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              decoration: BoxDecoration(
                border: Border(
                    top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.07))),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: widget.onOpenJournal,
                  child: Ink(
                    decoration: widget.journalActive
                        ? selectedTileDecoration(radius: 14)
                        : surfaceDecoration(cs,
                            color: cs.surfaceContainer,
                            radius: 14,
                            shadow: false),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 15),
                    child: Row(
                      children: [
                        Icon(Icons.edit_note,
                            color: widget.journalActive
                                ? kAccent
                                : cs.onSurfaceVariant),
                        const SizedBox(width: 12),
                        Text(
                          "Napló",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// ---- egy define önálló nézete: a napló sorainak élő nézete ----

class DefineView extends StatefulWidget {
  const DefineView({
    super.key,
    required this.item,
    required this.store,
    required this.text,
    required this.sec,
    required this.ranges,
    required this.scroll,
    required this.menuBuilder,
    required this.onEdit,
    required this.onJump,
    required this.onActivity,
  });

  final DefineItem item;
  final DefineStore store;
  final String text; // a teljes napló szövege
  final List<bool> sec; // soronként
  final List<DefRange> ranges;
  final ScrollController scroll;
  final EditableTextContextMenuBuilder menuBuilder;
  final void Function(String partId, String text) onEdit; // naplóbeli rész
  final ValueChanged<int> onJump; // a napló karakter-pozíciója
  final VoidCallback onActivity;

  @override
  State<DefineView> createState() => _DefineViewState();
}

class _DefineViewState extends State<DefineView> {
  final Map<String, SectionController> _ctrls = {};

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  SectionController _ctrlFor(String key, String text, List<bool> sec, Color col) {
    final c = _ctrls.putIfAbsent(key, () => SectionController());
    c.secColor = col;
    c.sec = sec;
    if (c.text != text) {
      final o = c.selection.isValid
          ? math.min(text.length, math.max(0, c.selection.baseOffset))
          : text.length;
      c.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: o),
      );
    }
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final safeTop = MediaQuery.paddingOf(context).top;
    final item = widget.item;
    final store = widget.store;
    final divider = Container(height: 1.5, color: Colors.white.withValues(alpha: 0.16));

    // a rész helye a naplóban (null: önálló szöveg, vagy nincs tartománya)
    DefRange? rangeOf(DefinePart p) {
      if (p.text != null) return null;
      for (final r in widget.ranges) {
        if (r.id == p.id) return r;
      }
      return null;
    }

    int? lastStart;
    for (final p in item.parts) {
      final r = rangeOf(p);
      if (r != null) lastStart = r.start;
    }

    // a fejléc a define színével enyhén átitatva
    final headBg = Color.alphaBlend(
        Color(item.color).withValues(alpha: 0.14), cs.surfaceContainerHighest);
    final tagBg = cs.surfaceContainerHighest.withValues(alpha: 0.6);

    final children = <Widget>[
      // név, hely, szín
      Container(
        width: double.infinity,
        color: headBg,
        padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: Color(item.color),
                    shape: BoxShape.circle,
                    boxShadow: softShadow(blur: 12, dy: 0, alpha: 0.6),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(item.name,
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: "Ugrás a naplóban",
                  icon: const Icon(Icons.north_east),
                  onPressed:
                      lastStart == null ? null : () => widget.onJump(lastStart!),
                ),
              ],
            ),
            if (item.folder.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 26, top: 2),
                child: Text(item.folder,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
              ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: ColorPickerRow(
                value: item.color,
                onChanged: (c) {
                  item.color = c;
                  store.changed();
                },
              ),
            ),
          ],
        ),
      ),
    ];

    for (var pi = 0; pi < item.parts.length; pi++) {
      final part = item.parts[pi];
      final range = rangeOf(part);
      if (pi > 0) children.add(divider);
      // a rész tagjei
      children.add(Container(
        width: double.infinity,
        color: tagBg,
        padding: const EdgeInsets.fromLTRB(18, 10, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TagEditor(
                key: ValueKey("tags-${part.id}"),
                selected: part.tags,
                all: store.tags,
                onAdd: (t) {
                  part.tags.add(t);
                  store.changed();
                },
                onRemove: (t) {
                  part.tags.remove(t);
                  store.changed();
                },
                onCreate: (t) {
                  store.tags.add(t);
                  part.tags.add(t);
                  store.changed();
                },
              ),
            ),
            if (item.parts.length > 1 && range != null)
              IconButton(
                tooltip: "Ugrás a naplóban",
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.north_east, size: 20),
                onPressed: () => widget.onJump(range.start),
              ),
          ],
        ),
      ));
      // a rész szövege: önálló (saját) vagy a napló tartománya
      final own = part.text != null;
      if (!own && range == null) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Text("(üres)", style: TextStyle(color: cs.onSurfaceVariant)),
        ));
        continue;
      }
      final String segText;
      final List<bool> segSec;
      if (own) {
        segText = part.text!;
        segSec = const [false];
      } else {
        final r = range!;
        final s0 = math.min(r.start, widget.text.length);
        final e0 = math.min(r.end, widget.text.length);
        segText = widget.text.substring(s0, e0);
        final row0 = "\n".allMatches(widget.text.substring(0, s0)).length;
        final cnt = "\n".allMatches(segText).length + 1;
        segSec = [
          for (var i = 0; i < cnt; i++) row0 + i < widget.sec.length && widget.sec[row0 + i],
        ];
      }
      final c = _ctrlFor(part.id, segText, segSec, cs.onSurface);
      children.add(TextField(
        controller: c,
        maxLines: null,
        scrollPhysics: const NeverScrollableScrollPhysics(),
        keyboardType: TextInputType.multiline,
        style: kEditorTextStyle,
        contextMenuBuilder: widget.menuBuilder,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: "Írj ide…",
          hintStyle: TextStyle(color: cs.onSurfaceVariant),
          contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        ),
        onChanged: (t) {
          widget.onActivity();
          if (own) {
            part.text = t;
            store.changed();
          } else {
            widget.onEdit(part.id, t);
          }
        },
      ));
    }

    // az egész egy emelt kártya, mögötte a naplóval azonos háttér
    return SingleChildScrollView(
      controller: widget.scroll,
      padding: EdgeInsets.fromLTRB(12, safeTop + 52, 12, 160),
      child: Container(
        decoration: surfaceDecoration(cs,
            color: cs.surfaceContainerLow, radius: 24),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
