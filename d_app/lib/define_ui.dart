import "dart:math" as math;

import "package:flutter/material.dart";

import "config.dart";
import "define_store.dart";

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

// ---- jelölés a naplóban: színes vonal balra, két pötty a végein ----

class DefineMark {
  const DefineMark(this.top, this.bottom, this.color);

  final double top;
  final double bottom;
  final Color color;
}

class DefinePainter extends CustomPainter {
  const DefinePainter(this.marks);

  final List<DefineMark> marks;

  @override
  void paint(Canvas canvas, Size size) {
    const x = 7.0;
    for (final m in marks) {
      final line = Paint()
        ..color = m.color
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      final dot = Paint()..color = m.color;
      final top = m.top + 5;
      final bottom = math.max(top, m.bottom - 5);
      canvas.drawLine(Offset(x, top), Offset(x, bottom), line);
      canvas.drawCircle(Offset(x, top), 4, dot);
      canvas.drawCircle(Offset(x, bottom), 4, dot);
    }
  }

  @override
  bool shouldRepaint(DefinePainter old) => true;
}

// ---- szín: előre megadott + szabad (árnyalat-csúszka) ----

class ColorPickerRow extends StatelessWidget {
  const ColorPickerRow({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final hue = HSVColor.fromColor(Color(value)).hue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in kDefineColors)
              GestureDetector(
                onTap: () => onChanged(c),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c == value ? Colors.white : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
        Slider(
          value: math.min(360.0, math.max(0.0, hue)),
          min: 0,
          max: 360,
          activeColor: Color(value),
          onChanged: (h) => onChanged(
              HSVColor.fromAHSV(1, h, 0.7, 0.95).toColor().toARGB32()),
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
    color: selected ? kAccent.withValues(alpha: 0.25) : cs.surfaceContainerHigh,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: selected ? kAccent : cs.outlineVariant),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, 4, onRemove != null ? 4 : 8, 4),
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
              ActionChip(
                visualDensity: VisualDensity.compact,
                label: Text(widget.selected.isEmpty ? "Tagek megadása" : "+",
                    style: const TextStyle(fontSize: 13)),
                onPressed: () => setState(() => _open = true),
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
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: "Keresés / új tag",
                    border: const OutlineInputBorder(),
                    suffixIcon: _canCreate
                        ? IconButton(
                            tooltip: "Új tag létrehozása",
                            icon: const Icon(Icons.add_circle_outline),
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

Future<DefineRequest?> showDefineSheet(
    BuildContext context, DefineStore store) {
  return showModalBottomSheet<DefineRequest>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      side: BorderSide(color: Colors.black, width: 1),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _DefineSheet(store: store),
    ),
  );
}

class _DefineSheet extends StatefulWidget {
  const _DefineSheet({required this.store});

  final DefineStore store;

  @override
  State<_DefineSheet> createState() => _DefineSheetState();
}

class _DefineSheetState extends State<_DefineSheet> {
  final TextEditingController _path = TextEditingController();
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = widget.store;
    final (path, isList) = normalizePath(_path.text);
    final existing = path.isEmpty ? null : store.byPath(path);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text("Define",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          TextField(
            controller: _path,
            autofocus: true,
            autocorrect: false,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: "Path és név",
              hintText: "Projects/D_app/név",
              border: const OutlineInputBorder(),
              errorText: _error,
              helperText: "A végi / listát jelent: Projects/D_app/TODO/",
            ),
          ),
          const SizedBox(height: 14),
          if (existing != null)
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                      color: Color(existing.color), shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Már létezik, a kijelölés hozzáadódik: ${existing.name}",
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            )
          else ...[
            Text("Szín", style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            ColorPickerRow(
                value: _color, onChanged: (c) => setState(() => _color = c)),
          ],
          const SizedBox(height: 10),
          Text("Tagek", style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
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
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kAccent,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => _submit(existing, path, isList),
            child: Text(existing != null ? "Hozzáadás" : "Define",
                style: const TextStyle(fontWeight: FontWeight.w800)),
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
    required this.onDelete,
  });

  final DefineStore store;
  final bool journalActive;
  final String? activeId;
  final VoidCallback onOpenJournal;
  final ValueChanged<DefineItem> onOpenDefine;
  final ValueChanged<DefineItem> onDelete;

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
      out.add(InkWell(
        onTap: () {
          if (item != null) {
            widget.onOpenDefine(item);
          } else {
            setState(() => open ? _collapsed.add(c.path) : _collapsed.remove(c.path));
          }
        },
        onLongPress: item == null ? null : () => widget.onDelete(item),
        child: Container(
          color: active ? kAccent : null,
          padding: EdgeInsets.fromLTRB(8 + depth * 16.0, 0, 8, 0),
          height: 40,
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: hasKids
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        iconSize: 20,
                        icon: Icon(
                            open ? Icons.expand_more : Icons.chevron_right,
                            color: active ? Colors.black : cs.onSurface),
                        onPressed: () => setState(() =>
                            open ? _collapsed.add(c.path) : _collapsed.remove(c.path)),
                      )
                    : null,
              ),
              if (item != null) ...[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                      color: Color(item.color), shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
              ] else ...[
                Icon(Icons.folder_outlined,
                    size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15, color: active ? Colors.black : cs.onSurface),
                ),
              ),
              if (item != null && item.isList)
                Icon(Icons.format_list_bulleted,
                    size: 16, color: active ? Colors.black : cs.onSurfaceVariant),
            ],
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
    return Material(
      color: cs.surfaceContainerHigh,
      elevation: 16,
      shadowColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(18)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Text("Define",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text("Még nincs define",
                          style: TextStyle(color: cs.onSurfaceVariant)))
                  : ListView(children: rows),
            ),
            InkWell(
              onTap: widget.onOpenJournal,
              child: Container(
                color: widget.journalActive ? kAccent : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  children: [
                    Icon(Icons.edit_note,
                        color: widget.journalActive ? Colors.black : cs.onSurface),
                    const SizedBox(width: 12),
                    Text(
                      "Napló",
                      style: TextStyle(
                        fontSize: 16,
                        color: widget.journalActive ? Colors.black : cs.onSurface,
                      ),
                    ),
                  ],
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
    required this.lines,
    required this.sec,
    required this.def,
    required this.scroll,
    required this.menuBuilder,
    required this.onEdit,
    required this.onJump,
    required this.onActivity,
  });

  final DefineItem item;
  final DefineStore store;
  final List<String> lines; // a teljes napló sorai
  final List<bool> sec;
  final List<String> def;
  final ScrollController scroll;
  final EditableTextContextMenuBuilder menuBuilder;
  final void Function(String partId, int run, String text) onEdit;
  final ValueChanged<int> onJump; // a napló sora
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
    final grey = cs.surfaceContainerHighest;

    int? lastStart;
    for (final p in item.parts) {
      final runs = runsForPart(widget.def, p.id);
      if (runs.isNotEmpty) lastStart = runs.first.$1;
    }

    final children = <Widget>[
      // név, hely, szín
      Container(
        width: double.infinity,
        color: grey,
        padding: EdgeInsets.fromLTRB(20, safeTop + 44, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                      color: Color(item.color), shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(item.name,
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700)),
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
              Text(item.folder,
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            ColorPickerRow(
              value: item.color,
              onChanged: (c) {
                item.color = c;
                store.changed();
              },
            ),
          ],
        ),
      ),
    ];

    for (var pi = 0; pi < item.parts.length; pi++) {
      final part = item.parts[pi];
      final runs = runsForPart(widget.def, part.id);
      if (pi > 0) {
        children.add(Container(
          height: 2,
          margin: const EdgeInsets.symmetric(vertical: 4),
          color: cs.outline,
        ));
      }
      // a rész tagjei
      children.add(Container(
        width: double.infinity,
        color: grey,
        padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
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
            if (item.parts.length > 1 && runs.isNotEmpty)
              IconButton(
                tooltip: "Ugrás a naplóban",
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.north_east, size: 20),
                onPressed: () => widget.onJump(runs.first.$1),
              ),
          ],
        ),
      ));
      if (runs.isEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Text("(üres)",
              style: TextStyle(color: cs.onSurfaceVariant)),
        ));
        continue;
      }
      for (var ri = 0; ri < runs.length; ri++) {
        final (s, e) = runs[ri];
        if (ri > 0) {
          children.add(Divider(height: 1, color: cs.outlineVariant));
        }
        final text = widget.lines.sublist(s, e).join("\n");
        final c = _ctrlFor("${part.id}#$ri", text, widget.sec.sublist(s, e),
            cs.onSurface);
        children.add(TextField(
          controller: c,
          maxLines: null,
          scrollPhysics: const NeverScrollableScrollPhysics(),
          keyboardType: TextInputType.multiline,
          style: kEditorTextStyle,
          contextMenuBuilder: widget.menuBuilder,
          decoration: const InputDecoration(
            border: InputBorder.none,
            contentPadding: EdgeInsets.fromLTRB(16, 10, 16, 10),
          ),
          onChanged: (t) {
            widget.onActivity();
            widget.onEdit(part.id, ri, t);
          },
        ));
      }
    }
    children.add(const SizedBox(height: 160));

    return SingleChildScrollView(
      controller: widget.scroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
