import "dart:async";
import "dart:convert";

import "package:flutter/material.dart";
import "package:flutter/services.dart";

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
const TextStyle _headerStyle =
    TextStyle(fontSize: 20, height: 1.5, fontWeight: FontWeight.w700);
const double _indentStep = 12; // egy szint behúzása
const String _sentinel = "\u200B"; // a sor eleji láthatatlan jelölő

int _clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

// vázlat (QTask): név és alap szöveg
// felugró lista eleme
class _MenuAct {
  const _MenuAct(this.icon, this.label, this.run);

  final IconData icon;
  final String label;
  final Future<void> Function() run;
}

class _MqItem {
  const _MqItem(this.name, this.base);

  final String name;
  final String base;
}

// egy állapot-pillanatkép a visszavonáshoz: sorok, jelölők, szintek, fókusz
class _Snap {
  const _Snap(this.lines, this.sec, this.lvl, this.row, this.caret);

  final List<String> lines;
  final List<bool> sec;
  final List<int> lvl;
  final int row;
  final int caret;
}

// bal felső (most: felső középső) értesítés, 1.5 mp-ig látszik
class _Note {
  const _Note(this.id, this.text);

  final int id;
  final String text;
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
  // soronkénti szerkesztés (lásd: sorok)
  List<int> _ids = [];
  int _nextId = 1;
  final Map<int, TextEditingController> _rowCtrl = {};
  final Map<int, FocusNode> _rowFocus = {};
  final Map<int, GlobalKey> _rowKey = {};
  int? _focusId;
  int? _markId; // a jelölés horgonya
  int? _endId; // a tartomány másik vége (a legutóbbi hosszú nyomás)
  List<String> _regLines = []; // belső vágólap: sorok, szerkezettel
  List<bool> _regSec = [];
  List<int> _regLvl = [];
  String _regText = ""; // a belső vágólap szövege (a rendszerével való egyezéshez)
  final FocusNode _addFocus = FocusNode();
  final TextEditingController _addCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();

  final List<_MqItem> _mq = []; // a legrégebbi van elöl
  final List<_Snap> _undo = [];
  final List<_Snap> _redo = [];
  DateTime _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);

  final List<_Note> _notes = [];
  int _noteId = 0;

  bool _qOpen = false;
  _MqItem? _actionItem; // melyik QTask-nál van kinyitva a művelet-sor

  @override
  void initState() {
    super.initState();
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
    for (final c in _rowCtrl.values) {
      c.dispose();
    }
    for (final f in _rowFocus.values) {
      f.dispose();
    }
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
      _setRows(doc.lines, doc.sec, doc.lvl);
      _mq
        ..clear()
        ..addAll([for (final e in doc.qtask) _MqItem(e["name"]!, e["base"]!)]);
      _legacyJournal = doc.legacyJournal;
      _legacyQtask = doc.legacyQtask;
      _legacyPending = doc.migrated;
      _savedJournal = doc.migrated ? "" : _journalJson();
      setState(() => _loaded = true);
      _focusAt(_ids.first, 0);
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

  // ---- sorok ----
  // A napló sorai (_metaLines, _metaSec, _metaLvl) az igazság. Minden sornak stabil
  // azonosítója van (_ids), ehhez tartozik a szövegvezérlő és a fókusz. A vezérlő
  // szövege egy láthatatlan jelölővel kezdődik: ebből látszik, ha a sor elején törölnek.

  int _idxOf(int id) => _ids.indexOf(id);

  // a kurzor helye a sor szövegében (a jelölő nélkül)
  int _caretOf(int id) {
    final c = _rowCtrl[id];
    if (c == null || !c.selection.isValid) return 0;
    final off = c.selection.baseOffset - 1;
    final max = c.text.length - 1;
    return off < 0 ? 0 : (off > max ? max : off);
  }

  void _forgetRow(int id) {
    _rowCtrl.remove(id)?.dispose();
    _rowFocus.remove(id)?.dispose();
    _rowKey.remove(id);
  }

  void _removeRows(int from, int to) {
    _removeRowsLifting(_metaLines, _metaSec, _metaLvl, from, to);
    for (var i = from; i <= to; i++) {
      _forgetRow(_ids[i]);
    }
    _ids.removeRange(from, to + 1);
  }

  void _insertRow(int at, String text, bool sec, int lvl) {
    _metaLines.insert(at, text);
    _metaSec.insert(at, sec);
    _metaLvl.insert(at, lvl);
    _ids.insert(at, _nextId++);
  }

  void _setRows(List<String> lines, List<bool> sec, List<int> lvl) {
    for (final id in _ids) {
      _forgetRow(id);
    }
    _ids
      ..clear()
      ..addAll([for (var i = 0; i < lines.length; i++) _nextId++]);
    _metaLines = List<String>.of(lines);
    _metaSec = List<bool>.of(sec);
    _metaLvl = List<int>.of(lvl);
  }

  // a vezérlők szövegét a sorokhoz igazítja (gépelés közben nem hívjuk, mert zavarná a kurzort)
  void _syncTexts() {
    for (var i = 0; i < _ids.length; i++) {
      final c = _rowCtrl[_ids[i]];
      if (c == null) continue;
      final want = "$_sentinel${_metaLines[i]}";
      if (c.text != want) {
        c.value = TextEditingValue(
          text: want,
          selection: TextSelection.collapsed(offset: want.length),
        );
      }
    }
  }

  // minden szerkesztés után: állapot, mentés; a fókuszált sor a képernyőn marad
  void _commit() {
    setState(() {});
    _syncTexts();
    _scheduleSave();
    _revealFocus();
  }

  void _revealFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focusId == null) return;
      final ctx = _rowKey[_focusId]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 120),
        );
      }
    });
  }

  // fókusz egy soron, a kurzor a sor szövegének `caret` helyére
  void _focusAt(int id, int caret) {
    _focusId = id;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = _rowCtrl[id];
      final f = _rowFocus[id];
      if (c == null || f == null) return;
      final max = c.text.length - 1;
      final pos = 1 + (caret < 0 ? 0 : (caret > max ? max : caret));
      c.selection = TextSelection.collapsed(offset: pos);
      f.requestFocus();
      _revealFocus();
    });
  }

  void _refocus() {
    final id = _focusId ?? (_ids.isEmpty ? null : _ids.first);
    if (id == null || _idxOf(id) < 0) return;
    _focusAt(id, _caretOf(id));
  }

  // értesítés: a képernyő tetején, 1.5 mp-ig
  void _notify(String text) {
    final id = ++_noteId;
    setState(() => _notes.add(_Note(id, text)));
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _notes.removeWhere((n) => n.id == id));
    });
  }

  // ---- visszavonás ----

  _Snap _snapNow() {
    final fid = _focusId;
    final row = fid == null || _idxOf(fid) < 0 ? 0 : _idxOf(fid);
    return _Snap(
      List<String>.of(_metaLines),
      List<bool>.of(_metaSec),
      List<int>.of(_metaLvl),
      row,
      fid == null ? 0 : _caretOf(fid),
    );
  }

  // gépelés közben 1 mp-en belül egy lépés; szerkezeti művelet mindig új lépés
  void _pushUndo({bool coalesce = false}) {
    final now = DateTime.now();
    if (coalesce && now.difference(_lastEdit) <= const Duration(seconds: 1)) {
      _lastEdit = now;
      return;
    }
    _undo.add(_snapNow());
    _redo.clear();
    _lastEdit = coalesce ? now : DateTime.fromMillisecondsSinceEpoch(0);
  }

  void _restore(_Snap s) {
    for (final id in _ids) {
      _forgetRow(id);
    }
    _ids
      ..clear()
      ..addAll([for (var i = 0; i < s.lines.length; i++) _nextId++]);
    _metaLines = List<String>.of(s.lines);
    _metaSec = List<bool>.of(s.sec);
    _metaLvl = List<int>.of(s.lvl);
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
    final row = _clampInt(s.row, 0, _ids.length - 1);
    _focusAt(_ids[row], s.caret);
    _commit();
  }

  void _undoAction() {
    if (_undo.isEmpty) return;
    _redo.add(_snapNow());
    _restore(_undo.removeLast());
  }

  void _redoAction() {
    if (_redo.isEmpty) return;
    _undo.add(_snapNow());
    _restore(_redo.removeLast());
  }

  // ---- gépelés ----

  // Egy sor szövege változott. A jelölő hiánya = törlés a sor elején.
  void _onRowChanged(int id, String raw) {
    final i = _idxOf(id);
    if (i < 0) return;
    if (!raw.startsWith(_sentinel)) {
      _mergeWithPrev(i, raw);
      return;
    }
    final text = raw.substring(1);
    if (text.contains("\n")) {
      _splitRow(i, text);
      return;
    }
    if (text == _metaLines[i]) return;
    _pushUndo(coalesce: true);
    _metaLines[i] = text;
    _focusId = id;
    setState(() {});
    _scheduleSave();
  }

  // Enter: a sor két (vagy több) sorra bomlik. Fejléc után a tartalom eggyel beljebb kezdődik.
  void _splitRow(int i, String text) {
    final parts = text.split("\n");
    _pushUndo();
    final d = _metaLvl[i];
    final bodyLvl = _metaSec[i] ? d + 1 : d;
    _metaLines[i] = parts.first;
    for (var k = 1; k < parts.length; k++) {
      _insertRow(i + k, parts[k], false, bodyLvl);
    }
    final last = i + parts.length - 1;
    _commit();
    if (parts.length == 2) {
      _focusAt(_ids[i + 1], 0);
    } else {
      _focusAt(_ids[last], parts.last.length);
    }
  }

  // Törlés a sor elején: a sor az előző sorba olvad. Fejléc csak üres sor fölé mozog.
  void _mergeWithPrev(int i, String rest) {
    if (i == 0) {
      _syncTexts();
      return;
    }
    final prev = i - 1;
    if (_metaSec[i]) {
      if (_metaSec[prev] || _metaLines[prev].trim().isNotEmpty) {
        _syncTexts();
        return;
      }
      _pushUndo();
      _removeRows(prev, prev);
      _metaLines[prev] = rest;
      _commit();
      _focusAt(_ids[prev], 0);
      return;
    }
    _pushUndo();
    final caret = _metaLines[prev].length;
    _metaLines[prev] = _metaLines[prev] + rest;
    _removeRows(i, i);
    _commit();
    _focusAt(_ids[prev], caret);
  }

  // ---- kijelölés és a felugró lista (hosszú nyomás) ----

  // Hosszú nyomás: az első nyomott sor lesz a jelölés (horgony), a következő hosszú nyomás
  // a tartomány másik vége. A lista a tartományra hat (jelölés nélkül az aktuális sorra).
  void _onLongPress(int id) {
    if (_markId == id) {
      _clearRange();
      return;
    }
    setState(() {
      _markId ??= id;
      _endId = id;
    });
    _showMenu();
  }

  void _clearRange() {
    if (_markId == null && _endId == null) return;
    setState(() {
      _markId = null;
      _endId = null;
    });
  }

  // a jelölt tartomány sorindexei (zárt intervallum); nincs jelölés: null
  ({int from, int to})? _rangeIdx() {
    final m = _markId == null ? -1 : _idxOf(_markId!);
    final e = _endId == null ? -1 : _idxOf(_endId!);
    if (m < 0 || e < 0) return null;
    return (from: m < e ? m : e, to: m < e ? e : m);
  }

  // a tartomány, ha van; különben az aktuális sor
  ({int from, int to})? _rangeOrFocus() {
    final r = _rangeIdx();
    if (r != null) return r;
    final fid = _focusId;
    final cur = fid == null ? -1 : _idxOf(fid);
    if (cur < 0) return null;
    return (from: cur, to: cur);
  }

  // A felugró lista elemei. Új művelet: új elem itt.
  List<_MenuAct> _menuActions(({int from, int to}) r) => [
        _MenuAct(Icons.content_copy, "Másolás", () => _copyRange(r)),
        _MenuAct(Icons.content_cut, "Kivágás", () => _cutRange(r)),
        _MenuAct(Icons.content_paste, "Beillesztés", _pasteAfterFocus),
        _MenuAct(Icons.title, "Szekció", () => _sectionFromRange(r)),
        if (_markId != null)
          _MenuAct(Icons.close, "Kijelölés törlése", () async => _clearRange()),
      ];

  Future<void> _showMenu() async {
    final r = _rangeOrFocus();
    if (r == null || !mounted) return;
    final acts = _menuActions(r);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final a in acts)
              ListTile(
                leading: Icon(a.icon),
                title: Text(a.label),
                onTap: () {
                  Navigator.pop(ctx);
                  _clearRange();
                  a.run();
                },
              ),
          ],
        ),
      ),
    );
  }

  // másolás: a sorok a belső vágólapra (szerkezettel) és a rendszer vágólapra (szöveg)
  Future<void> _copyRange(({int from, int to}) r) async {
    final lines = _metaLines.sublist(r.from, r.to + 1);
    _regLines = lines;
    _regSec = _metaSec.sublist(r.from, r.to + 1);
    _regLvl = _metaLvl.sublist(r.from, r.to + 1);
    _regText = lines.join("\n");
    await Clipboard.setData(ClipboardData(text: _regText));
    _notify("Másolva: ${lines.length} sor");
  }

  Future<void> _cutRange(({int from, int to}) r) async {
    await _copyRange(r);
    if (!mounted) return;
    _pushUndo();
    _removeRows(r.from, r.to);
    if (_ids.isEmpty) _insertRow(0, "", false, 0);
    final at = r.from < _ids.length ? r.from : _ids.length - 1;
    _commit();
    _focusAt(_ids[at], 0);
  }

  // beillesztés a fókuszált sor alá; a belső vágólap szerkezetét megőrzi, ha a szöveg egyezik
  Future<void> _pasteAfterFocus() async {
    final fid = _focusId;
    var cur = fid == null ? -1 : _idxOf(fid);
    if (cur < 0) cur = _ids.length - 1;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? "";
    if (!mounted || text.isEmpty) {
      _notify("A vágólap üres");
      return;
    }
    final useReg = _regLines.isNotEmpty && text == _regText;
    final lines =
        useReg ? _regLines : text.replaceAll("\r\n", "\n").split("\n");
    var minL = 0;
    if (useReg) {
      minL = _regLvl.first;
      for (final l in _regLvl) {
        if (l < minL) minL = l;
      }
    }
    final base = _metaLvl[cur] + (_metaSec[cur] ? 1 : 0);
    _pushUndo();
    for (var k = 0; k < lines.length; k++) {
      _insertRow(
        cur + 1 + k,
        lines[k],
        useReg && _regSec[k],
        useReg ? _regLvl[k] - minL + base : base,
      );
    }
    _normalizeMeta();
    final last = cur + lines.length;
    _commit();
    _focusAt(_ids[last], _metaLines[last].length);
  }

  // a szintek a sor fölötti sor alapján (fejléc után eggyel beljebb a legfeljebb)
  void _normalizeMeta() {
    if (_metaLvl.isEmpty) return;
    if (_metaLvl[0] != 0) _metaLvl[0] = 0;
    for (var i = 1; i < _metaLvl.length; i++) {
      if (_metaLvl[i] < 0) _metaLvl[i] = 0;
      final cap = _metaLvl[i - 1] + (_metaSec[i - 1] ? 1 : 0);
      if (_metaLvl[i] > cap) _metaLvl[i] = cap;
    }
  }

  // Szekció: egy sor esetén a sor lesz a fejléc; tartománynál név kérése, a sorok a tartalom.
  Future<void> _sectionFromRange(({int from, int to}) r) async {
    final from = r.from;
    final to = r.to;
    if (from == to) {
      if (_metaLines[from].trim().isEmpty) {
        _notify("Üres sorból nem lehet szekció");
        return;
      }
      if (_metaSec[from]) {
        _notify("Ez már szekció");
        return;
      }
      _pushUndo();
      _metaSec[from] = true;
      _insertRow(from + 1, "", false, _metaLvl[from] + 1);
      _commit();
      _focusAt(_ids[from + 1], 0);
      return;
    }
    final name = await _askName();
    if (name == null || name.isEmpty || !mounted) return;
    _pushUndo();
    final d = _metaLvl[from];
    var minL = d;
    for (var i = from; i <= to; i++) {
      if (_metaLvl[i] < minL) minL = _metaLvl[i];
    }
    final texts = _metaLines.sublist(from, to + 1);
    final secs = _metaSec.sublist(from, to + 1);
    final lvls = _metaLvl.sublist(from, to + 1);
    _removeRows(from, to);
    _insertRow(from, name, true, d);
    for (var k = 0; k < texts.length; k++) {
      _insertRow(from + 1 + k, texts[k], secs[k], lvls[k] - minL + d + 1);
    }
    _commit();
    _focusAt(_ids[from], name.length);
  }

  // eszköztár: a Szekció gomb a tartományra vagy az aktuális sorra
  Future<void> _sectionButton() async {
    final r = _rangeOrFocus();
    if (r == null) return;
    await _sectionFromRange(r);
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
    _refocus();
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

  // beillesztés szekcióként: a név a fejléc, az alap szöveg a tartalom; a QTask törlődik
  void _insertQTask(_MqItem item) {
    final fid = _focusId;
    var cur = fid == null ? -1 : _idxOf(fid);
    if (cur < 0) cur = _ids.length - 1;
    _pushUndo();
    final d = _metaLvl[cur];
    int head;
    if (_metaLines[cur].trim().isEmpty && !_metaSec[cur]) {
      _metaLines[cur] = item.name;
      _metaSec[cur] = true;
      head = cur + 1;
      _insertRow(head, item.base, false, d + 1);
    } else {
      _insertRow(cur, item.name, true, d);
      head = cur + 1;
      _insertRow(head, item.base, false, d + 1);
    }
    setState(() {
      _mq.remove(item);
      _qOpen = false;
      _actionItem = null;
    });
    _commit();
    _focusAt(_ids[head], item.base.length);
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
  // A sorok egymás alatt: minden sor külön szövegmező, a szint a bal margó (12 px × szint).
  Widget _buildEditor(ColorScheme cs) {
    final rng = _rangeIdx();
    return Padding(
      padding: const EdgeInsets.only(bottom: 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (var i = 0; i < _ids.length; i++) _buildRow(i, cs, rng)],
      ),
    );
  }

  Widget _buildRow(int i, ColorScheme cs, ({int from, int to})? rng) {
    final id = _ids[i];
    final ctrl = _rowCtrl.putIfAbsent(
      id,
      () => TextEditingController(text: "$_sentinel${_metaLines[i]}"),
    );
    final fn = _rowFocus.putIfAbsent(id, () => FocusNode());
    final key = _rowKey.putIfAbsent(id, () => GlobalKey());
    final sec = _metaSec[i];
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.translucent,
      onLongPress: () => _onLongPress(id),
      child: Container(
        color: rng != null && i >= rng.from && i <= rng.to
            ? cs.primaryContainer
            : null,
        padding: EdgeInsets.fromLTRB(
          _textLeft + _metaLvl[i] * _indentStep,
          sec ? _textTop + 6 : _textTop,
          _textRight,
          _textTop,
        ),
        child: TextField(
          controller: ctrl,
          focusNode: fn,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          style: sec ? _headerStyle : _editorStyle,
          decoration: const InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
          ),
          onChanged: (t) => _onRowChanged(id, t),
          onTap: () => _focusId = id,
        ),
      ),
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
