import "dart:async";
import "dart:convert";
import "dart:math" as math;

import "package:flutter/material.dart";
import "package:flutter/scheduler.dart";

import "cloud/drive_client.dart";
import "config.dart";
import "define_store.dart";
import "define_ui.dart";
import "history.dart";
import "storage_paths.dart";
import "ui.dart";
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

// egy állapot-pillanatkép: szöveg, szekció-jelölők soronként, a define-részek
// karakter-tartományai, kurzor
class _Snap {
  const _Snap(this.text, this.sec, this.offset, this.ranges);

  final String text;
  final List<bool> sec;
  final int offset;
  final List<DefRange> ranges;
}

// bal felső (most: felső középső) értesítés, 1.5 mp-ig látszik
class _Note {
  const _Note(this.id, this.text);

  final int id;
  final String text;
}

// A keret ezen át kéri az oldalsáv megnyitását, és innen tudja, hogy nyitva van-e.
// lista-jel: "- ", "* ", "1. ", "- [ ] " (behúzással); 1: behúzás, 2: jel, 3: szám, 4: szöveg
final _listRe = RegExp(r"^(\s*)((?:- \[[ x]\] |- |\* |(\d+)\. ))(.*)$");

class MobileEditorController {
  VoidCallback? openSidebar;
  final ValueNotifier<bool> sideOpen = ValueNotifier(false);

  void dispose() => sideOpen.dispose();
}

class MobileEditor extends StatefulWidget {
  const MobileEditor(
      {super.key, required this.drive, this.active, this.controller});

  final DriveClient drive;
  final MobileEditorController? controller;

  // igaz, amíg görgetsz vagy írsz (a keret ebből mutatja a saját elemeit)
  final ValueNotifier<bool>? active;

  @override
  State<MobileEditor> createState() => _MobileEditorState();
}

class _MobileEditorState extends State<MobileEditor>
    with WidgetsBindingObserver {
  late final SectionController _ctrl;

  // perzisztencia: ugyanaz a Drive-fájl, mint asztalon
  bool _loaded = false;
  String? _loadError;
  Timer? _saveTimer;
  Future<bool> _saveChain = Future.value(true);
  String _savedJournal = "";
  String _savedQt = "";
  JournalHistory _hist = JournalHistory(); // munkamenetek és előzmények
  Map<String, dynamic> _rawJournal = {}; // a fájl többi kulcsa, megmarad
  final FocusNode _editorFocus = FocusNode();
  final FocusNode _addFocus = FocusNode();
  final TextEditingController _addCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  TextPainter? _lastTp; // az utolsó elrendezés, a kurzor követéséhez
  List<_HistHit> _histHits = []; // az előzmény-jelek helye (pötty, +, -)

  final List<_MqItem> _mq = []; // a legrégebbi van elöl
  final List<_Snap> _undo = [];
  final List<_Snap> _redo = [];
  late _Snap _cur;
  DateTime _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);

  final List<_Note> _notes = [];
  int _noteId = 0;

  bool _qOpen = false;
  _MqItem? _actionItem; // melyik QTask-nál van kinyitva a művelet-sor

  // define rendszer
  final DefineStore _store = DefineStore();
  String _savedDef = "";
  bool _sideOpen = false;
  String? _viewDefine; // nyitott define azonosítója; null = napló
  final ScrollController _dScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _ctrl = SectionController();
    _cur = const _Snap("", [false], 0, []);
    _addFocus.addListener(() => setState(() {}));
    _store.addListener(_onStoreChanged);
    widget.controller?.openSidebar = _openSidebar;
    _scroll.addListener(_poke);
    _dScroll.addListener(_poke);
    _editorFocus.addListener(() {
      if (_editorFocus.hasFocus) _poke();
    });
    WidgetsBinding.instance.addObserver(this);
    _load();
    _poke();
  }

  // Görgetés vagy írás: az eszköztár és a keret elemei megjelennek,
  // 2 mp tétlenség után eltűnnek (Obsidian-szerűen).
  bool _chrome = true;
  Timer? _idleTimer;

  void _poke() {
    // építés / elrendezés közben nem módosítunk állapotot (a görgetés-figyelő
    // néha ilyenkor szól); ilyenkor a képkocka után futunk
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _poke();
      });
      return;
    }
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      _setChrome(false);
    });
    _setChrome(true);
  }

  void _setChrome(bool v) {
    if (_chrome == v && widget.active?.value == v) return;
    widget.active?.value = v;
    if (_chrome != v) setState(() => _chrome = v);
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
    _idleTimer?.cancel();
    if (_loaded) _flushAll();
    widget.controller?.openSidebar = null;
    widget.controller?.sideOpen.value = false;
    _store.removeListener(_onStoreChanged);
    _store.dispose();
    _dScroll.dispose();
    _ctrl.dispose();
    _editorFocus.dispose();
    _addFocus.dispose();
    _addCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- perzisztencia: napló és QTask a Drive-on ----

  // A mentéshez: a sorok és a szekció-jelölők a jelenlegi állapotból.
  List<String> _curLines() => _cur.text.split("\n");

  List<bool> _curSec(List<String> lines) => [
        for (var i = 0; i < lines.length; i++)
          i < _cur.sec.length && _cur.sec[i],
      ];

  String _journalJson() {
    final lines = _curLines();
    final sec = _curSec(lines);
    return jsonEncode({
      ..._rawJournal,
      "lines": lines,
      "sec": sec,
      "ranges": [
        for (final r in _cur.ranges) {"id": r.id, "s": r.start, "e": r.end},
      ],
      ..._hist.toJson(),
    });
  }

  String _qtaskJson() => jsonEncode([
        for (final e in _mq) {"name": e.name, "base": e.base},
      ]);

  Future<void> _load() async {
    try {
      final [j, q, d] = await Future.wait([
        widget.drive.read(kJournalPath),
        widget.drive.read(kQtaskPath),
        widget.drive.read(kDefinePath),
      ]);
      if (!mounted) return;
      if (j != null) {
        final m = jsonDecode(j) as Map<String, dynamic>;
        final lines = List<String>.from(m["lines"] as List);
        final sec = List<bool>.from(m["sec"] as List);
        final text = lines.join("\n");
        final s = sec.length == lines.length
            ? sec
            : List<bool>.filled(lines.length, false);
        final ranges = <DefRange>[];
        if (m["ranges"] is List) {
          for (final r in m["ranges"] as List) {
            ranges.add(DefRange(r["id"] as String, r["s"] as int, r["e"] as int));
          }
        } else if (m["def"] is List && (m["def"] as List).length == lines.length) {
          // régi, soronkénti jelölés: a rész első összefüggő sorai lesznek a tartomány
          final def = List<String>.from(m["def"] as List);
          var off = 0;
          final starts = <int>[];
          for (final l in lines) {
            starts.add(off);
            off += l.length + 1;
          }
          final seen = <String>{};
          for (var i = 0; i < lines.length; i++) {
            final id = def[i];
            if (id.isEmpty || seen.contains(id)) continue;
            seen.add(id);
            var j = i;
            while (j + 1 < lines.length && def[j + 1] == id) {
              j++;
            }
            ranges.add(DefRange(id, starts[i], starts[j] + lines[j].length));
          }
        }
        _rawJournal = Map<String, dynamic>.from(m);
        _hist = JournalHistory.fromJson(m, lines, s);
        _cur = _Snap(text, s, 0, ranges);
        _ctrl.sec = s;
        _ctrl.value = TextEditingValue(text: text);
      }
      if (q != null) {
        final items = jsonDecode(q) as List;
        _mq
          ..clear()
          ..addAll([
            for (final e in items)
              _MqItem(e["name"] as String, e["base"] as String),
          ]);
      }
      if (d != null) _store.loadJson(d);
      _savedJournal = _journalJson();
      _savedQt = _qtaskJson();
      _savedDef = _store.toJson();
      setState(() => _loaded = true);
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
    final lines = _curLines();
    _hist.commit(DateTime.now(), lines, _curSec(lines)); // a mentett állapot előzménye
    final j = _journalJson();
    final q = _qtaskJson();
    final d = _store.toJson();
    try {
      if (d != _savedDef) {
        await widget.drive.write(kDefinePath, d);
        _savedDef = d;
      }
      if (j != _savedJournal) {
        await widget.drive.write(kJournalPath, j);
        _savedJournal = j;
      }
      if (q != _savedQt) {
        await widget.drive.write(kQtaskPath, q);
        _savedQt = q;
      }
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
    } else if (caretY > top + vh - 130) {
      target = caretY - vh + 170; // az eszköztár fölött maradjon
    }
    target = target.clamp(0.0, pos.maxScrollExtent);
    if (target != top) _scroll.jumpTo(target);
  }

  void _afterChange() {
    if (_loaded) _scheduleSave();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureCaret());
  }

  // Gépelés után: a szekció-jelölők megmaradnak; ha a sorok száma változik,
  // a változott részen kívül eső sorok jelölése megmarad.
  List<bool> _reconcile(List<String> oldL, List<bool> oldS, List<String> newL) {
    if (oldL.length == newL.length) return _syncEmpty(newL, List.of(oldS));
    var pre = 0;
    while (pre < oldL.length && pre < newL.length && oldL[pre] == newL[pre]) {
      pre++;
    }
    var suf = 0;
    while (suf < oldL.length - pre &&
        suf < newL.length - pre &&
        oldL[oldL.length - 1 - suf] == newL[newL.length - 1 - suf]) {
      suf++;
    }
    final out = <bool>[
      ...oldS.sublist(0, pre),
      for (var i = pre; i < newL.length - suf; i++) false,
      ...oldS.sublist(oldL.length - suf),
    ];
    return _syncEmpty(newL, out);
  }

  // üres sorból nem lehet szekció
  List<bool> _syncEmpty(List<String> lines, List<bool> sec) {
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].isEmpty) sec[i] = false;
    }
    return sec;
  }

  void _onStoreChanged() {
    if (_loaded) _scheduleSave();
    if (mounted) setState(() {});
  }

  // ---- állapot ----

  void _onTyped(String text) {
    _poke();
    text = _continueList(text);
    final now = DateTime.now();
    final oldLines = _cur.text.split("\n");
    final newLines = text.split("\n");
    final sec = _reconcile(oldLines, _cur.sec, newLines);
    final ranges = shiftRanges(_cur.text, text, _cur.ranges);
    // 1 mp szünetnél új visszavonási lépés
    if (now.difference(_lastEdit) > const Duration(seconds: 1)) {
      _undo.add(_cur);
      _redo.clear();
    }
    _lastEdit = now;
    _cur = _Snap(text, sec, _offset, ranges);
    _ctrl.sec = sec;
    setState(() {});
    _afterChange();
  }

  // Enterre a lista-jel folytatódik; üres listaelemnél a jel törlődik (lista vége)
  String _continueList(String text) {
    final sel = _ctrl.selection;
    if (!sel.isValid || !sel.isCollapsed) return text;
    final at = sel.baseOffset;
    if (at < 1 || at > text.length || text.length != _cur.text.length + 1) {
      return text;
    }
    if (text[at - 1] != "\n") return text;
    final before = text.substring(0, at - 1);
    final prevStart = before.lastIndexOf("\n") + 1;
    final m = _listRe.firstMatch(before.substring(prevStart));
    if (m == null) return text;
    final tail = text.substring(at - 1); // a beírt sortörés és a folytatás
    if (m.group(4)!.trim().isEmpty) {
      final out = text.substring(0, prevStart) + m.group(1)! + tail;
      _ctrl.value = TextEditingValue(
          text: out,
          selection: TextSelection.collapsed(offset: prevStart + m.group(1)!.length + 1));
      return out;
    }
    var marker = m.group(2)!;
    if (m.group(3) != null) {
      marker = "${int.parse(m.group(3)!) + 1}. ";
    } else if (marker.startsWith("- [")) {
      marker = "- [ ] ";
    }
    final prefix = m.group(1)! + marker;
    final out = text.substring(0, at) + prefix + text.substring(at);
    _ctrl.value = TextEditingValue(
        text: out,
        selection: TextSelection.collapsed(offset: at + prefix.length));
    return out;
  }

  // Kijelölt sorok (paragrafusok) listaelemmé: "- " jel; ha mind az, lekerül
  void _listFromSelection(EditableTextState es) {
    final sel = _ctrl.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    es.hideToolbar();
    final lines = List.of(_cur.text.split("\n"));
    final sec = List.of(_cur.sec);
    final r1 = _rowOf(sel.start);
    final r2 = math.min(_rowOf(sel.end), lines.length - 1);
    final rows = [
      for (var r = r1; r <= r2; r++)
        if (r < sec.length && !sec[r] && lines[r].trim().isNotEmpty) r,
    ];
    if (rows.isEmpty) return;
    final allListed = rows.every((r) => _listRe.hasMatch(lines[r]));
    for (final r in rows) {
      final m = _listRe.firstMatch(lines[r]);
      lines[r] = allListed
          ? (m == null ? lines[r] : m.group(1)! + m.group(4)!)
          : (m != null ? lines[r] : "- ${lines[r]}");
    }
    _apply(lines, sec, _lineStart(lines, r2) + lines[r2].length);
    _editorFocus.requestFocus();
  }

  // programozott változtatás: visszavonható lépés
  void _apply(List<String> lines, List<bool> sec, int offset,
      {List<DefRange>? ranges}) {
    ranges ??= shiftRanges(_cur.text, lines.join("\n"), _cur.ranges);
    _undo.add(_cur);
    _redo.clear();
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
    final text = lines.join("\n");
    final o = _clampInt(offset, 0, text.length);
    _cur = _Snap(text, sec, o, ranges);
    _ctrl.sec = sec;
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
    _ctrl.sec = s.sec;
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

  // ---- szekció (desktop: ms) ----

  // A sor szövege lesz a szekció neve. Ha van ugyanilyen nevű QTask, az
  // törlődik, és az alap szövege a sor alá kerül. Visszaadja az új kurzort.
  int _makeSection(List<String> lines, List<bool> sec, int row) {
    final name = lines[row].trim();
    // ha a fölötte lévő sor nem üres, a szekció elé üres sor kerül
    if (row > 0 && lines[row - 1].trim().isNotEmpty) {
      lines.insert(row, "");
      sec.insert(row, false);
      row++;
    }
    sec[row] = true;

    final idx = _mq.lastIndexWhere((e) => e.name == name);
    final base = idx < 0 ? "" : _mq[idx].base;
    _mq.removeWhere((e) => e.name == name);

    if (base.isNotEmpty) {
      lines.insert(row + 1, base);
      sec.insert(row + 1, false);
      return _lineStart(lines, row + 1) + base.length;
    }
    if (row + 1 >= lines.length) {
      lines.add("");
      sec.add(false);
    }
    return _lineStart(lines, row + 1);
  }

  void _sectionButton() {
    final lines = List.of(_cur.text.split("\n"));
    final sec = List.of(_cur.sec);
    final row = _rowOf(_offset);
    final name = lines[row].trim();
    if (name.isEmpty) {
      _notify("Üres sorból nem lehet szekció");
      return;
    }
    final o = _makeSection(lines, sec, row);
    _notify("Szekció: $name");
    _apply(lines, sec, o);
  }

  // ---- kijelölés menü ----

  // Másolás, Kivágás, Beillesztés + Szekció és Define (kijelölésnél).
  // Egyedi tálca a D stílusában (sötét, lekerekített, fekete keret).
  // full: false (a define nézetében) csak Kivágás, Másolás, Beillesztés.
  Widget _buildContextMenu(BuildContext ctx, EditableTextState es,
      {bool full = true}) {
    final cs = Theme.of(ctx).colorScheme;
    final hasSel = full && !es.textEditingValue.selection.isCollapsed;
    final entries = <(String, VoidCallback, bool)>[
      if (es.cutEnabled)
        ("Kivágás", () => es.cutSelection(SelectionChangedCause.toolbar), false),
      if (es.copyEnabled)
        ("Másolás", () => es.copySelection(SelectionChangedCause.toolbar), false),
      if (es.pasteEnabled)
        ("Beillesztés", () => es.pasteText(SelectionChangedCause.toolbar), false),
      if (hasSel) ("Szekció", () => _sectionFromSelection(es), false),
      if (hasSel) ("Lista", () => _listFromSelection(es), false),
      if (hasSel)
        ("Define", () => _defineFromSelection(es), true),
    ];
    final anchors = es.contextMenuAnchors;
    return TextSelectionToolbar(
      anchorAbove: anchors.primaryAnchor,
      anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
      toolbarBuilder: (context, child) => Container(
        decoration: surfaceDecoration(cs,
            color: cs.surfaceContainerHighest, radius: 16),
        clipBehavior: Clip.antiAlias,
        child: Material(type: MaterialType.transparency, child: child),
      ),
      children: [
        for (var i = 0; i < entries.length; i++)
          TextSelectionToolbarTextButton(
            padding: TextSelectionToolbarTextButton.getPadding(
                i, entries.length),
            onPressed: entries[i].$2,
            child: Text(
              entries[i].$1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: entries[i].$3 ? FontWeight.w800 : FontWeight.w500,
                color: entries[i].$3 ? kAccent : cs.onSurface,
              ),
            ),
          ),
      ],
    );
  }

  // ---- define ----

  // A kijelölt szöveg (karakterről karakterre) define-hoz kötése: a felugró ablak
  // kéri a path-ot, színt, tageket; a napló szövege nem változik, csak a
  // tartomány kerül a nyilvántartásba.
  Future<void> _defineFromSelection(EditableTextState es) async {
    final sel = _ctrl.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    es.hideToolbar();
    final text = _ctrl.text;
    var st = sel.start;
    var en = sel.end;
    // a kezdő / záró sortörés nem tartozik bele
    while (en > st && text[en - 1] == "\n") {
      en--;
    }
    while (st < en && text[st] == "\n") {
      st++;
    }
    if (en <= st) return;
    final req = await showDefineSheet(context, _store);
    if (req == null || !mounted) return;
    final res = _store.apply(req);
    _apply(List.of(_cur.text.split("\n")), List.of(_cur.sec), sel.end,
        ranges: [..._cur.ranges, DefRange(res.part.id, st, en)]);
    _notify(res.added
        ? "Hozzáadva: ${res.item.name}"
        : "Define létrejött: ${res.item.name}");
  }

  // Önálló define / új lista-elem: nincs a naplóban, saját szöveget kap.
  Future<void> _newStandalone({String initialPath = ""}) async {
    final req = await showDefineSheet(context, _store, initialPath: initialPath);
    if (req == null || !mounted) return;
    final res = _store.apply(req, standalone: true);
    _notify(res.added
        ? "Hozzáadva: ${res.item.name}"
        : "Define létrejött: ${res.item.name}");
    _openDefine(res.item);
  }

  // hosszú nyomás az oldalsáv elemén
  Future<void> _itemMenu(DefineItem item) async {
    final cs = Theme.of(context).colorScheme;
    Widget tile(IconData icon, String label, String id, BuildContext ctx) =>
        ListTile(
          leading: Icon(icon),
          title: Text(label),
          onTap: () => Navigator.of(ctx).pop(id),
        );
    final act = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: cs.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 10, bottom: 8),
              child: GrabHandle(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(item.name,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ),
            if (item.isList)
              tile(Icons.add, "Új elem hozzáadása", "add", ctx),
            tile(Icons.delete_outline, "Törlés", "delete", ctx),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (act == "add") {
      _newStandalone(initialPath: item.path);
    } else if (act == "delete") {
      _confirmDelete(item);
    }
  }

  void _setSide(bool v) {
    if (v) FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _sideOpen = v);
    widget.controller?.sideOpen.value = v;
  }

  void _openSidebar() => _setSide(true);

  // Vízszintes húzás: jobbra nyitja az oldalsávot, balra zárja. A figyelő a
  // legfelső rétegen fut (nem versenyez a görgetéssel és a szöveggel).
  Offset? _swipeStart;

  void _swipeDown(PointerDownEvent e) => _swipeStart = e.position;

  void _swipeUp(PointerUpEvent e) {
    final s = _swipeStart;
    _swipeStart = null;
    if (s == null) return;
    final d = e.position - s;
    if (d.dx.abs() < 70 || d.dx.abs() < 2 * d.dy.abs()) return;
    if (d.dx > 0 && !_sideOpen && !_qOpen) {
      _openSidebar();
    } else if (d.dx < 0 && _sideOpen) {
      _setSide(false);
    }
  }

  void _openJournal() {
    setState(() => _viewDefine = null);
    _setSide(false);
  }

  void _openDefine(DefineItem item) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _viewDefine = item.id;
      _qOpen = false;
    });
    _setSide(false);
    // a lista a legutolsó résznél nyílik meg
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_dScroll.hasClients) return;
      _dScroll.jumpTo(
          item.parts.length > 1 ? _dScroll.position.maxScrollExtent : 0);
    });
  }

  // ugrás a naplóban a megadott karakter-pozícióra
  void _jumpToJournal(int offset) {
    final off = _clampInt(offset, 0, _cur.text.length);
    setState(() => _viewDefine = null);
    _ctrl.selection = TextSelection.collapsed(offset: off);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tp = _lastTp;
      if (tp == null || !_scroll.hasClients) return;
      final y = tp.getOffsetForCaret(TextPosition(offset: off), Rect.zero).dy +
          _textTop;
      _scroll.jumpTo(
          math.min(_scroll.position.maxScrollExtent, math.max(0.0, y - 120)));
    });
  }

  // a define nézetében szerkesztett szöveg visszaírása a naplóba
  void _onSegmentEdit(String partId, String text) {
    final oldText = _cur.text;
    DefRange? r;
    for (final x in _cur.ranges) {
      if (x.id == partId) r = x;
    }
    if (r == null) return;
    final s = math.min(r.start, oldText.length);
    final e = math.min(r.end, oldText.length);
    final oldSeg = oldText.substring(s, e);
    if (oldSeg == text) return;
    // a szakaszon belüli változás helye (közös előtag / utótag)
    final m = math.min(oldSeg.length, text.length);
    var pre = 0;
    while (pre < m && oldSeg.codeUnitAt(pre) == text.codeUnitAt(pre)) {
      pre++;
    }
    var suf = 0;
    while (suf < m - pre &&
        oldSeg.codeUnitAt(oldSeg.length - 1 - suf) ==
            text.codeUnitAt(text.length - 1 - suf)) {
      suf++;
    }
    final newFull = oldText.substring(0, s) + text + oldText.substring(e);
    var ranges = shiftRangesAt(s + pre, oldSeg.length - suf - pre,
        text.length - suf - pre, _cur.ranges);
    // a szerkesztett rész tartománya mindig a teljes szakasz
    ranges = [
      for (final x in ranges)
        x.id == partId ? DefRange(partId, s, s + text.length) : x,
    ];
    final sec =
        _reconcile(oldText.split("\n"), _cur.sec, newFull.split("\n"));
    final now = DateTime.now();
    if (now.difference(_lastEdit) > const Duration(seconds: 1)) {
      _undo.add(_cur);
      _redo.clear();
    }
    _lastEdit = now;
    final o = _clampInt(_cur.offset, 0, newFull.length);
    _cur = _Snap(newFull, sec, o, ranges);
    _ctrl.sec = sec;
    _ctrl.value = TextEditingValue(
      text: newFull,
      selection: TextSelection.collapsed(offset: o),
    );
    setState(() {});
    _scheduleSave();
  }

  Future<void> _confirmDelete(DefineItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Törlöd: ${item.name}?"),
        content: const Text("A define megszűnik, a napló szövege megmarad (az önálló szöveg elvész)."),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text("Mégse")),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text("Törlés")),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final ids = item.parts.map((p) => p.id).toSet();
    _apply(List.of(_cur.text.split("\n")), List.of(_cur.sec), _offset,
        ranges: [
          for (final r in _cur.ranges)
            if (!ids.contains(r.id)) r,
        ]);
    if (_viewDefine == item.id) setState(() => _viewDefine = null);
    _store.remove(item);
    _notify("Define törölve: ${item.name}");
  }

  // A kijelölt sorok elé szekció-sor kerül; a nevet felugró ablak kéri be.
  Future<void> _sectionFromSelection(EditableTextState es) async {
    final sel = _ctrl.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    es.hideToolbar();
    final row = _rowOf(sel.start);
    final name = await _askSectionName();
    if (name == null || name.isEmpty || !mounted) return;
    final lines = List.of(_cur.text.split("\n"));
    final sec = List.of(_cur.sec);
    if (row >= lines.length) return;
    var at = row;
    // ha a fölötte lévő sor nem üres, a szekció elé üres sor kerül
    if (at > 0 && lines[at - 1].trim().isNotEmpty) {
      lines.insert(at, "");
      sec.insert(at, false);
      at++;
    }
    lines.insert(at, name);
    sec.insert(at, true);
    _notify("Szekció: $name");
    _apply(lines, sec, _lineStart(lines, at + 1));
    _editorFocus.requestFocus();
  }

  Future<String?> _askSectionName() {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        void ok() => Navigator.of(ctx).pop(c.text.trim());
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            decoration: surfaceDecoration(cs,
                color: cs.surfaceContainerHigh, radius: 24),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text("Új szekció",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: c,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => ok(),
                  decoration: fieldDecoration(cs, hint: "Szekció neve"),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text("Mégse"),
                    ),
                    TextButton(
                      onPressed: ok,
                      child: const Text("Létrehozás",
                          style: TextStyle(
                              color: kAccent, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      // a bezáródó ablak még használhatja a vezérlőt
      Future.delayed(const Duration(milliseconds: 500), c.dispose);
    });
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

  // beillesztés: szekcióként a kurzor sorába, a QTask törlődik a listából
  void _insertQTask(_MqItem item) {
    final lines = List.of(_cur.text.split("\n"));
    final sec = List.of(_cur.sec);
    final row = _rowOf(_offset);
    if (lines[row].trim().isEmpty) {
      lines[row] = item.name;
    } else {
      lines.insert(row, item.name);
      sec.insert(row, false);
    }
    final o = _makeSection(lines, sec, row);
    setState(() {
      _qOpen = false;
      _actionItem = null;
    });
    _apply(lines, sec, o);
    _editorFocus.requestFocus();
  }

  // ---- megjelenítés ----

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    _ctrl.secColor = cs.onSurface;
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

    final dItem = _viewDefine == null ? null : _store.byId(_viewDefine!);
    final showDefine = dItem != null;
    final lineCount = _cur.text.split("\n").length;
    final sideW = math.min(320.0, MediaQuery.sizeOf(context).width * 0.85);

    return PopScope(
      // vissza gomb: előbb az oldalsávot zárja, a define-ból a naplóra lép
      canPop: !_sideOpen && !showDefine,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_sideOpen) {
          _setSide(false);
        } else if (showDefine) {
          _openJournal();
        }
      },
      child: Scaffold(
        body: TextFieldTapRegion(
          // expand: a rejtett (Offstage) napló mellett sem zsugorodik 0 méretűre
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: showDefine,
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: _buildEditor(cs),
                ),
              ),
              if (dItem != null)
                Positioned.fill(
                  child: DefineView(
                    key: ValueKey(dItem.id),
                    item: dItem,
                    store: _store,
                    text: _cur.text,
                    sec: [
                      for (var i = 0; i < lineCount; i++)
                        i < _cur.sec.length && _cur.sec[i],
                    ],
                    ranges: _cur.ranges,
                    scroll: _dScroll,
                    menuBuilder: (c, es) =>
                        _buildContextMenu(c, es, full: false),
                    onEdit: _onSegmentEdit,
                    onJump: _jumpToJournal,
                    onActivity: _poke,
                  ),
                ),
              // eszköztár: a szöveg fölött lebeg, tétlenül lecsúszik és eltűnik
              if (!showDefine)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Builder(builder: (_) {
                    final show = _chrome || _qOpen || _addFocus.hasFocus;
                    return IgnorePointer(
                      ignoring: !show,
                      child: AnimatedSlide(
                        offset: show ? Offset.zero : const Offset(0, 1.3),
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                        child: AnimatedOpacity(
                          opacity: show ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: _buildToolbar(cs),
                        ),
                      ),
                    );
                  }),
                ),
              if (_qOpen && !showDefine) ...[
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
              // oldalsáv: define fa + Napló
              if (_sideOpen)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _setSide(false),
                    child: const ColoredBox(color: Color(0x73000000)),
                  ),
                ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: sideW,
                child: IgnorePointer(
                  ignoring: !_sideOpen,
                  child: AnimatedSlide(
                    offset: _sideOpen ? Offset.zero : const Offset(-1.05, 0),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: DefineSidebar(
                      store: _store,
                      journalActive: !showDefine,
                      activeId: dItem?.id,
                      onOpenJournal: _openJournal,
                      onOpenDefine: _openDefine,
                      onMenu: _itemMenu,
                      onNew: _newStandalone,
                    ),
                  ),
                ),
              ),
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
                              horizontal: 16, vertical: 10),
                          decoration: surfaceDecoration(cs,
                              color: cs.surfaceContainerHighest, radius: 14),
                          child: Text(
                            n.text,
                            style:
                                TextStyle(fontSize: 13, color: cs.onSurface),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // vízszintes húzás figyelője (átlátszó, a legfelső rétegen)
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: _swipeDown,
                  onPointerUp: _swipeUp,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // a részek karakter-tartományainak jelölése (a rész színével)
  List<DefineMark> _defineMarks(TextPainter tp) {
    final len = _ctrl.text.length;
    final out = <DefineMark>[];
    for (final r in _cur.ranges) {
      final item = _store.byPart(r.id);
      if (item == null) continue;
      final a = math.min(r.start, len);
      final b = math.min(r.end, len);
      if (b <= a) continue;
      final boxes = tp.getBoxesForSelection(
          TextSelection(baseOffset: a, extentOffset: b));
      out.add(DefineMark([
        for (final bx in boxes)
          Rect.fromLTRB(bx.left + _textLeft, bx.top + _textTop,
              bx.right + _textLeft, bx.bottom + _textTop),
      ], Color(item.color)));
    }
    return out;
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
        final marks = _defineMarks(tp);
        _histHits = _historyHits(tp);
        // alul hely az eszköztárnak, hogy az utolsó sor is kiolvasható legyen
        final h = _textTop + tp.height + _toolbarHeight + 56;
        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            children: [
              // define-jelölések: színes vonal és két pötty a sorok mellett
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: DefinePainter(marks)),
                ),
              ),
              Positioned.fill(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _editorFocus,
                  autofocus: true,
                  maxLines: null,
                  // a görgetést a külső SingleChildScrollView végzi; a mező
                  // saját görgetése lenyelte a felfelé húzást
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
                  contextMenuBuilder: _buildContextMenu,
                ),
              ),
              // előzmény-jelek a sorok jobb szélén (+, pötty, -)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: HistoryPainter(_histHits, cs.onSurfaceVariant, w - 8),
                  ),
                ),
              ),
              // a jel melletti koppintás megnyitja az előzményeket; a többi érintés a szövegé
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: 28,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapUp: (d) => _onHistTap(d.localPosition.dy),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---- előzmények: jelek és megjelenítés ----

  // Sorok jelei: "+" ha a sor üres volt, pötty ha módosult, "-" a törölt sorok helye.
  List<_HistHit> _historyHits(TextPainter tp) {
    final lines = _ctrl.text.split("\n");
    final out = <_HistHit>[];
    final lh = tp.preferredLineHeight;
    var start = 0;
    for (var i = 0; i < lines.length; i++) {
      final meta = _hist.metaAt(i);
      final caret = tp.getOffsetForCaret(TextPosition(offset: start), Rect.zero);
      final top = caret.dy + _textTop;
      if (meta.sess != null) {
        final st = _hist.sessionStart(meta.sess!);
        out.add(_HistHit(top, lh, i,
            gap: false,
            added: false,
            meta: meta,
            sep: true,
            label: st == null ? "" : fmtStamp(st)));
      }
      final gapOld = _olderGap(meta.gap);
      if (gapOld.isNotEmpty) {
        out.add(_HistHit(top, lh, i,
            gap: true, added: false, meta: LineMeta(gap: gapOld)));
      }
      if (_hist.olderCount(meta.h) > 0) {
        out.add(_HistHit(top, lh, i,
            gap: false, added: meta.h.first.b == null, meta: meta));
      }
      start += lines[i].length + 1;
    }
    final tailOld = _olderGap(_hist.tail);
    if (tailOld.isNotEmpty) {
      final end = tp.height + _textTop;
      out.add(_HistHit(end, lh, lines.length,
          gap: true, added: false, meta: LineMeta(gap: tailOld)));
    }
    return out;
  }

  // A futó munkamenetben törölt sorok nem látszanak.
  List<HistDeletion> _olderGap(List<HistDeletion> g) => [
        for (final d in g)
          if (!_hist.isRunSession(d.s)) d,
      ];

  void _onHistTap(double y) {
    _HistHit? best;
    var bestD = 18.0;
    for (final h in _histHits) {
      if (h.sep) continue;
      final cy = h.gap ? h.top - 2 : h.top + h.height / 2;
      final d = (cy - y).abs();
      if (d < bestD) {
        bestD = d;
        best = h;
      }
    }
    if (best == null) return;
    _showHistory(best);
  }

  void _showHistory(_HistHit h) {
    final lines = _ctrl.text.split("\n");
    final rows = <Widget>[];
    if (h.gap) {
      for (final d in h.meta.gap) {
        if (rows.isNotEmpty) rows.add(const Divider(height: 24));
        rows.addAll(_histRows(d.h, "(törölve)"));
      }
    } else {
      final cur = h.line < lines.length ? lines[h.line] : "";
      rows.addAll(_histRows(h.meta.h, cur.isEmpty ? "(üres)" : cur));
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rows,
            ),
          ),
        ),
      ),
    );
  }

  // Egy sor előzményei: eredeti - [munkamenet] - a következő változat - ... - jelenlegi
  // A futó munkamenet változásai kimaradnak; az utolsó látszó érték a futás előtti.
  List<Widget> _histRows(List<HistChange> h, String current) {
    final n = _hist.olderCount(h);
    if (n == 0) return const [];
    final rows = <Widget>[_histText("eredeti", h.first.b ?? "(üres)")];
    for (var k = 0; k < n; k++) {
      final st = _hist.sessionStart(h[k].s);
      rows.add(_histStamp(st == null ? h[k].s : fmtStamp(st)));
      if (k + 1 < n) {
        rows.add(_histText(null, h[k + 1].b ?? "(üres)"));
      } else if (n < h.length) {
        rows.add(_histText(null, h[n].b ?? "(üres)"));
      } else {
        rows.add(_histText(null, current));
      }
    }
    return rows;
  }

  Widget _histText(String? label, String v) {
    final style = TextStyle(
      fontSize: 15,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurface,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(label == null ? v : "$label: $v", style: style),
    );
  }

  Widget _histStamp(String s) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        "— $s —",
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildToolbar(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Container(
        decoration: surfaceDecoration(cs,
            color: cs.surfaceContainerHigh, radius: 24),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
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
                            color: _qOpen ? kAccent : cs.onSurface,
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
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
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

// Egy előzmény-jel helye a rajzolóban (y: a sor teteje, magassága, sorszáma).
class _HistHit {
  const _HistHit(this.top, this.height, this.line,
      {required this.gap,
      required this.added,
      required this.meta,
      this.sep = false,
      this.label = ""});

  final bool sep; // munkamenet-elválasztó: hullámos vonal és dátum a sor előtt
  final String label; // az elválasztó dátuma

  final double top;
  final double height;
  final int line;
  final bool gap; // törölt sorok (-), különben módosítás (pötty vagy +)
  final bool added; // a sor üres volt (hozzáadás): "+"
  final LineMeta meta;
}

// Az előzmény-jelek rajzolója: "-" a törölt sorok helyén, "+" vagy pötty a módosult sorokon.
class HistoryPainter extends CustomPainter {
  const HistoryPainter(this.hits, this.color, this.x);

  final List<_HistHit> hits;
  final Color color;
  final double x;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final dot = Paint()..color = color;
    for (final h in hits) {
      if (h.sep) {
        _drawSep(canvas, size, h);
        continue;
      }
      if (h.gap) {
        canvas.drawLine(Offset(x - 5, h.top - 2), Offset(x + 5, h.top - 2), line);
      } else {
        final cy = h.top + h.height / 2;
        if (h.added) {
          canvas.drawLine(Offset(x - 4, cy), Offset(x + 4, cy), line);
          canvas.drawLine(Offset(x, cy - 4), Offset(x, cy + 4), line);
        } else {
          canvas.drawCircle(Offset(x, cy), 3, dot);
        }
      }
    }
  }

  void _drawSep(Canvas canvas, Size size, _HistHit h) {
    final y = h.top - 6;
    final wave = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(_textLeft, y);
    var sx = _textLeft;
    var up = true;
    while (sx < size.width - _textRight) {
      sx += 8;
      path.quadraticBezierTo(sx - 4, y + (up ? -3 : 3), sx, y);
      up = !up;
    }
    canvas.drawPath(path, wave);
    final tp = TextPainter(
      text: TextSpan(
        text: h.label,
        style: TextStyle(fontSize: 11, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.width - tp.width) / 2, y - tp.height - 2));
  }

  @override
  bool shouldRepaint(covariant HistoryPainter old) => true;
}
