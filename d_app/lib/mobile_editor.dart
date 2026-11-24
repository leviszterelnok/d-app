import "dart:async";
import "dart:convert";

import "package:flutter/material.dart";

import "cloud/drive_client.dart";
import "config.dart";
import "journal_store.dart";
import "storage_paths.dart";
import "widgets/copyable_error.dart";

// Mobil nézet: egy szövegmező a billentyűzet fölötti eszköztárral.
// A kódblokkok kerettel, sorszámozással és nyelvcímkével rajzolódnak
// (CustomPaint), a szöveg a mező alatt ugyanazzal a TextPainter-rel készül.

const double _toolbarHeight = 48;
const double _textTop = 8;
const double _textLeft = 16;
const double _textRight = 16;
const TextStyle _editorStyle = TextStyle(fontSize: 16, height: 1.5);

int _clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

int _lineStart(List<String> lines, int row) {
  var o = 0;
  for (var i = 0; i < row; i++) {
    o += lines[i].length + 1;
  }
  return o;
}

// vázlat (QTask): név és alap szöveg
class _MqItem {
  const _MqItem(this.name, this.base);

  final String name;
  final String base;
}

// egy állapot-pillanatkép: szöveg, kurzor
class _Snap {
  const _Snap(this.text, this.offset);

  final String text;
  final int offset;
}

// bal felső (most: felső középső) értesítés, 1.5 mp-ig látszik
class _Note {
  const _Note(this.id, this.text);

  final int id;
  final String text;
}

// A szövegmező stílusa: a szekció-fejlécek félkövérek és nagyobbak. A jelölőket
// a szerkesztő állítja be a sorokkal együtt.
class _StyledController extends TextEditingController {
  List<bool> sec = [];

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? _editorStyle;
    final lines = text.split("\n");
    final children = <TextSpan>[];
    for (var i = 0; i < lines.length; i++) {
      final isSec = i < sec.length && sec[i];
      final st = isSec
          ? base.copyWith(fontWeight: FontWeight.w700, fontSize: 20)
          : base;
      final t = i < lines.length - 1 ? "${lines[i]}\n" : lines[i];
      children.add(TextSpan(text: t, style: st));
    }
    return TextSpan(style: base, children: children);
  }
}

// Sorok törlése a szekció-szabállyal: a törölt fejlécek után a tartalom szintje eggyel csökken.
void _removeRowsLifting(
  List<String> lines,
  List<bool> sec,
  List<int> lvl,
  int from,
  int to,
) {
  final lift = List<int>.filled(lines.length, 0);
  for (var h = from; h <= to; h++) {
    if (!sec[h]) continue;
    for (var j = to + 1; j < lines.length && lvl[j] > lvl[h]; j++) {
      lift[j]++;
    }
  }
  for (var j = to + 1; j < lines.length; j++) {
    final nl = lvl[j] - lift[j];
    lvl[j] = nl < 0 ? 0 : nl;
  }
  lines.removeRange(from, to + 1);
  sec.removeRange(from, to + 1);
  lvl.removeRange(from, to + 1);
}

class MobileEditor extends StatefulWidget {
  const MobileEditor({super.key, required this.drive});

  final DriveClient drive;

  @override
  State<MobileEditor> createState() => _MobileEditorState();
}

class _MobileEditorState extends State<MobileEditor>
    with WidgetsBindingObserver {
  late final _StyledController _ctrl;

  // perzisztencia: ugyanaz a Drive-fájl, mint asztalon
  bool _loaded = false;
  String? _loadError;
  Timer? _saveTimer;
  Future<bool> _saveChain = Future.value(true);
  String _savedJournal = "";
  // a sorokhoz tartozó szekció-jelölők és szintek, a mentés megőrzi őket
  List<String> _metaLines = [""];
  List<bool> _metaSec = [false];
  List<int> _metaLvl = [0];
  String? _legacyJournal;
  String? _legacyQtask;
  bool _legacyPending = false;
  final FocusNode _editorFocus = FocusNode();
  final FocusNode _addFocus = FocusNode();
  final TextEditingController _addCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  TextPainter? _lastTp; // az utolsó elrendezés, a kurzor követéséhez

  final List<_MqItem> _mq = []; // a legrégebbi van elöl
  final List<_Snap> _undo = [];
  final List<_Snap> _redo = [];
  late _Snap _cur;
  DateTime _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);

  final List<_Note> _notes = [];
  int _noteId = 0;

  bool _qOpen = false;
  _MqItem? _actionItem; // melyik QTask-nál van kinyitva a művelet-sor

  @override
  void initState() {
    super.initState();
    _ctrl = _StyledController();
    _cur = const _Snap("", 0);
    _addFocus.addListener(() => setState(() {}));
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  // háttérbe kerüléskor (mobilon ez a kilépés) azonnal mentünk
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _loaded) _flushAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    if (_loaded) _flushAll();
    _ctrl.dispose();
    _editorFocus.dispose();
    _addFocus.dispose();
    _addCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- perzisztencia: napló és QTask a Drive-on ----

  String _journalJson() {
    return encodeJournal(JournalDoc(
      lines: _metaLines,
      sec: _metaSec,
      lvl: _metaLvl,
      qtask: [for (final e in _mq) {"name": e.name, "base": e.base}],
    ));
  }

  Future<void> _load() async {
    try {
      final [j, q] = await Future.wait([
        widget.drive.read(kJournalPath),
        widget.drive.read(kQtaskPath),
      ]);
      if (!mounted) return;
      final doc = decodeJournal(j, q);
      final text = doc.lines.join("\n");
      _cur = _Snap(text, 0);
      _metaLines = doc.lines;
      _metaSec = doc.sec;
      _metaLvl = doc.lvl;
      _ctrl.sec = doc.sec;
      _ctrl.value = TextEditingValue(text: text);
      _mq
        ..clear()
        ..addAll([for (final e in doc.qtask) _MqItem(e["name"]!, e["base"]!)]);
      _legacyJournal = doc.legacyJournal;
      _legacyQtask = doc.legacyQtask;
      _legacyPending = doc.migrated;
      _savedJournal = doc.migrated ? "" : _journalJson();
      setState(() => _loaded = true);
      if (doc.migrated) _flushAll();
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    }
  }

  // Változás után 0,8 mp nyugalom, aztán mentés.
  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _flushAll);
  }

  // Azonnali mentés; a mentések sorban futnak. Visszatérés: sikerült-e.
  Future<bool> _flushAll() {
    _saveTimer?.cancel();
    _saveChain = _saveChain.then((_) => _doSave());
    return _saveChain;
  }

  Future<bool> _doSave() async {
    final j = _journalJson();
    if (j == _savedJournal) return true;
    try {
      if (_legacyPending) {
        // előbb a másolat, csak utána írunk át bármit
        await backupLegacy(widget.drive, _legacyJournal, _legacyQtask);
        _legacyPending = false;
      }
      await widget.drive.write(kJournalPath, j);
      _savedJournal = j;
      return true;
    } catch (e) {
      if (mounted) _notify("Mentési hiba: $e");
      return false;
    }
  }

  // ---- segédek ----

  int get _offset => _ctrl.selection.isValid
      ? _clampInt(_ctrl.selection.baseOffset, 0, _ctrl.text.length)
      : _ctrl.text.length;

  int _rowOf(int offset) =>
      "\n".allMatches(_ctrl.text.substring(0, offset)).length;

  // értesítés: a képernyő tetején, 1.5 mp-ig
  void _notify(String text) {
    final id = ++_noteId;
    setState(() => _notes.add(_Note(id, text)));
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _notes.removeWhere((n) => n.id == id));
    });
  }

  // a kurzor látható maradjon a görgetett területen
  void _ensureCaret() {
    final tp = _lastTp;
    if (tp == null || !_scroll.hasClients) return;
    final caretY = tp
            .getOffsetForCaret(TextPosition(offset: _offset), Rect.zero)
            .dy +
        _textTop;
    final pos = _scroll.position;
    final top = pos.pixels;
    final vh = pos.viewportDimension;
    double target = top;
    if (caretY < top + 40) {
      target = caretY - 80;
    } else if (caretY > top + vh - 80) {
      target = caretY - vh + 120;
    }
    target = target.clamp(0.0, pos.maxScrollExtent);
    if (target != top) _scroll.jumpTo(target);
  }

  void _afterChange() {
    if (_loaded) _scheduleSave();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureCaret());
  }

  // ---- állapot ----

  // a szekció-jelölők és szintek követése: minden szövegváltozás után
  void _syncMeta(String text) {
    final lines = text.split("\n");
    final m = reconcileMeta(_metaLines, _metaSec, _metaLvl, lines);
    _metaLines = lines;
    _metaSec = m.sec;
    _metaLvl = m.lvl;
    _ctrl.sec = m.sec;
  }

  void _onTyped(String text) {
    final now = DateTime.now();
    // 1 mp szünetnél új visszavonási lépés
    if (now.difference(_lastEdit) > const Duration(seconds: 1)) {
      _undo.add(_cur);
      _redo.clear();
    }
    _lastEdit = now;
    _syncMeta(text);
    _cur = _Snap(text, _offset);
    setState(() {});
    _afterChange();
  }

  // programozott változtatás: visszavonható lépés
  void _apply(List<String> lines, int offset,
      {List<bool>? sec, List<int>? lvl}) {
    _undo.add(_cur);
    _redo.clear();
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
    final text = lines.join("\n");
    final o = _clampInt(offset, 0, text.length);
    if (sec != null && lvl != null) {
      _metaLines = List<String>.of(lines);
      _metaSec = sec;
      _metaLvl = lvl;
      _ctrl.sec = sec;
    } else {
      _syncMeta(text);
    }
    _cur = _Snap(text, o);
    _ctrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: o),
    );
    setState(() {});
    _afterChange();
  }

  void _restore(_Snap s) {
    _cur = s;
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
    _syncMeta(s.text);
    _ctrl.value = TextEditingValue(
      text: s.text,
      selection: TextSelection.collapsed(
          offset: _clampInt(s.offset, 0, s.text.length)),
    );
    setState(() {});
    _afterChange();
  }

  void _undoAction() {
    if (_undo.isEmpty) return;
    _redo.add(_cur);
    _restore(_undo.removeLast());
  }

  void _redoAction() {
    if (_redo.isEmpty) return;
    _undo.add(_cur);
    _restore(_redo.removeLast());
  }

  // ---- QTask panel ----

  void _toggleQ() {
    if (_qOpen) {
      _closeQ();
    } else {
      setState(() => _qOpen = true);
      // megnyitáskor a hozzáadó mező kap fókuszt
      _addFocus.requestFocus();
    }
  }

  // bezáráskor a szerkesztő kapja vissza a fókuszt, ahol volt
  void _closeQ() {
    setState(() {
      _qOpen = false;
      _actionItem = null;
    });
    _editorFocus.requestFocus();
  }

  // formátum: "Név: alap szöveg" (a név kötelező)
  void _addQTask() {
    final raw = _addCtrl.text.trim();
    final colon = raw.indexOf(":");
    final name = (colon < 0 ? raw : raw.substring(0, colon)).trim();
    final base = colon < 0 ? "" : raw.substring(colon + 1).trim();
    if (name.isEmpty) {
      _notify("Név kötelező");
      return;
    }
    final replaced = _mq.any((e) => e.name == name);
    setState(() {
      _mq.removeWhere((e) => e.name == name);
      _mq.add(_MqItem(name, base));
      _addCtrl.clear();
    });
    _scheduleSave();
    _notify(replaced
        ? "$kPanelName frissítve: $name"
        : "$kPanelName mentve: $name");
  }

  void _editQTask(_MqItem item) {
    setState(() {
      _mq.remove(item);
      _actionItem = null;
      _addCtrl.text =
          item.base.isEmpty ? item.name : "${item.name}: ${item.base}";
      _addCtrl.selection =
          TextSelection.collapsed(offset: _addCtrl.text.length);
    });
    _scheduleSave();
    _addFocus.requestFocus();
  }

  void _deleteQTask(_MqItem item) {
    setState(() {
      _mq.remove(item);
      _actionItem = null;
    });
    _scheduleSave();
    _notify("$kPanelName törölve: ${item.name}");
  }

  // beillesztés szekcióként a kurzor sorába (a név a fejléc, az alap szöveg a tartalom),
  // a QTask a listából törlődik
  void _insertQTask(_MqItem item) {
    final lines = List<String>.of(_cur.text.split("\n"));
    final sec = List<bool>.of(_metaSec);
    final lvl = List<int>.of(_metaLvl);
    final row = _rowOf(_offset);
    final d = lvl[row];
    if (lines[row].trim().isEmpty && !sec[row]) {
      lines[row] = item.name;
      sec[row] = true;
    } else {
      lines.insert(row, item.name);
      sec.insert(row, true);
      lvl.insert(row, d);
    }
    final head = row + 1;
    lines.insert(head, item.base);
    sec.insert(head, false);
    lvl.insert(head, d + 1);
    setState(() {
      _mq.remove(item);
      _qOpen = false;
      _actionItem = null;
    });
    _scheduleSave();
    _apply(lines, _lineStart(lines, head) + item.base.length,
        sec: sec, lvl: lvl);
    _editorFocus.requestFocus();
  }

  // Szekció gomb: kijelölés nélkül az aktuális sor lesz a fejléc, a kurzor az új
  // tartalmi sorba kerül. Kijelöléssel a kijelölt sorok (mozgatva) új szekció tartalma
  // lesz, a név bekérése után.
  Future<void> _sectionButton() async {
    final sel = _ctrl.selection;
    final lines = List<String>.of(_cur.text.split("\n"));
    final sec = List<bool>.of(_metaSec);
    final lvl = List<int>.of(_metaLvl);
    if (!sel.isValid || sel.isCollapsed) {
      final row = _rowOf(_offset);
      if (lines[row].trim().isEmpty) {
        _notify("Üres sorból nem lehet szekció");
        return;
      }
      if (sec[row]) {
        _notify("Ez már szekció");
        return;
      }
      sec[row] = true;
      lines.insert(row + 1, "");
      sec.insert(row + 1, false);
      lvl.insert(row + 1, lvl[row] + 1);
      _apply(lines, _lineStart(lines, row + 1), sec: sec, lvl: lvl);
      return;
    }
    final from = _rowOf(sel.start);
    final to = _rowOf(sel.end);
    final name = await _askName();
    if (name == null || name.isEmpty) return;
    final d = lvl[from];
    var minL = lvl[from];
    for (var i = from; i <= to; i++) {
      if (lvl[i] < minL) minL = lvl[i];
    }
    final texts = lines.sublist(from, to + 1);
    final secs = sec.sublist(from, to + 1);
    final lvls = lvl.sublist(from, to + 1);
    _removeRowsLifting(lines, sec, lvl, from, to);
    lines.insert(from, name);
    sec.insert(from, true);
    lvl.insert(from, d);
    for (var i = 0; i < texts.length; i++) {
      lines.insert(from + 1 + i, texts[i]);
      sec.insert(from + 1 + i, secs[i]);
      lvl.insert(from + 1 + i, lvls[i] - minL + d + 1);
    }
    _apply(lines, _lineStart(lines, from), sec: sec, lvl: lvl);
  }

  Future<String?> _askName() {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Szekció neve"),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Mégse"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text("OK"),
          ),
        ],
      ),
    ).whenComplete(c.dispose);
  }

  // ---- megjelenítés ----

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;

    if (!_loaded) {
      return Scaffold(
        body: Center(
          child: _loadError == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: CopyableError(
                      message: "Nem sikerült betölteni: $_loadError"),
                ),
        ),
      );
    }

    return Scaffold(
      body: TextFieldTapRegion(
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    child: _buildEditor(cs),
                  ),
                ),
                _buildToolbar(cs),
              ],
            ),
            if (_qOpen) ...[
              // a háttérre koppintás bezárja a QTask-ot
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: _toolbarHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeQ,
                  // a háttér homályosodik, hogy a QTask panel elváljon tőle
                  child: const ColoredBox(
                    color: Color(0x73000000),
                    child: SizedBox.expand(),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: _toolbarHeight,
                child: Center(child: _buildQPanel(cs)),
              ),
            ],
            // értesítések: a képernyő tetején, az író paneltől távol
            Positioned(
              left: 0,
              right: 0,
              top: top + 8,
              child: IgnorePointer(
                child: Column(
                  children: [
                    for (final n in _notes)
                      Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          n.text,
                          style: TextStyle(fontSize: 13, color: cs.onSurface),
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

  // a szöveg és a kódkeretek egy rétegben: a TextPainter ugyanazt méri, mint a mező
  Widget _buildEditor(ColorScheme cs) {
    return LayoutBuilder(
      builder: (ctx, c) {
        final w = c.maxWidth;
        final innerW = w - _textLeft - _textRight;
        final tp = TextPainter(
          text: _ctrl.buildTextSpan(
              context: ctx, style: _editorStyle, withComposing: false),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: innerW < 0 ? 0 : innerW);
        _lastTp = tp;
        final h = _textTop + tp.height + 120;
        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            children: [
              Positioned.fill(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _editorFocus,
                  autofocus: true,
                  maxLines: null,
                  // a belső görgetést kikapcsoljuk: a húzás a külső görgetőt mozgatja
                  scrollPhysics: const NeverScrollableScrollPhysics(),
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  style: _editorStyle,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.fromLTRB(
                        _textLeft, _textTop, _textRight, _textTop),
                    hintText: "Írj ide…",
                  ),
                  onChanged: _onTyped,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildToolbar(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Material(
        color: cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.black, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
        top: false,
        child: SizedBox(
          height: _toolbarHeight,
          child: Row(
            children: [
              _toolButton(Icons.undo, "Visszavonás",
                  _undo.isEmpty ? null : _undoAction),
              _toolButton(
                  Icons.redo, "Újra", _redo.isEmpty ? null : _redoAction),
              _toolButton(Icons.title, "Szekció", _sectionButton),
              Expanded(
                child: ExcludeFocus(
                  child: IconButton(
                    tooltip: kPanelName,
                    onPressed: _toggleQ,
                    icon: Text(
                      "Q",
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: _qOpen ? cs.primary : cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
        ),
      );
  }

  // ExcludeFocus: a gomb nem veszi el a fókuszt, így a billentyűzet nyitva marad
  Widget _toolButton(IconData icon, String tip, VoidCallback? onTap) {
    return Expanded(
      child: ExcludeFocus(
        child: IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon),
        ),
      ),
    );
  }

  // QTask panel: nincs saját háttere, csak a hozzáadó sor és a listaelemek
  Widget _buildQPanel(ColorScheme cs) {
    final list = _mq.reversed.toList();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildAddRow(cs),
            const SizedBox(height: 8),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text("Még nincs $kPanelName",
                    style: TextStyle(color: cs.onSurfaceVariant)),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: list.length,
                  itemBuilder: (_, i) => _buildItem(list[i], cs),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // a hozzáadó sor ugyanolyan doboz, mint a listaelemek; fókuszban kijelölve
  Widget _buildAddRow(ColorScheme cs) {
    final focused = _addFocus.hasFocus;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: focused ? cs.primary : cs.outlineVariant,
          width: focused ? 2 : 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: TextField(
        controller: _addCtrl,
        focusNode: _addFocus,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _addQTask(),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          hintText: "Új $kPanelName (Név: alap szöveg)",
          hintStyle: TextStyle(color: cs.onSurfaceVariant),
        ),
      ),
    );
  }

  // kompakt ikongomb a QTask elem műveleteihez (a sor magasságát nem növeli)
  Widget _qAction(IconData icon, String tip, VoidCallback onTap, Color color) {
    return ExcludeFocus(
      child: IconButton(
        tooltip: tip,
        onPressed: onTap,
        icon: Icon(icon, size: 20, color: color),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 36, height: 28),
      ),
    );
  }

  Widget _buildItem(_MqItem item, ColorScheme cs) {
    final selected = identical(_actionItem, item);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: cs.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: cs.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _insertQTask(item),
          onLongPress: () =>
              setState(() => _actionItem = selected ? null : item),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name,
                        style: TextStyle(
                            fontWeight: FontWeight.w600, color: cs.onSurface)),
                    if (selected) ...[
                      // hosszú nyomásra az alap szöveg helyén ikonok jelennek
                      // meg ugyanabban a sorban, így nem nő a magasság/szélesség
                      const Spacer(),
                      _qAction(Icons.content_paste_rounded, "Beillesztés",
                          () => _insertQTask(item), cs.primary),
                      _qAction(Icons.edit_rounded, "Szerkesztés",
                          () => _editQTask(item), cs.onSurface),
                      _qAction(Icons.delete_outline_rounded, "Törlés",
                          () => _deleteQTask(item), cs.error),
                    ] else if (item.base.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(item.base,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13, color: cs.onSurfaceVariant)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
