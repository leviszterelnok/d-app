import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter/gestures.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:google_fonts/google_fonts.dart";

import "cloud/drive_client.dart";
import "config.dart";
import "journal_store.dart";
import "storage_paths.dart";
import "widgets/copyable_error.dart";

const _journalPath = kJournalPath;
const _qtaskPath = kQtaskPath;

enum _Mode { normal, insert, visual }

// mq vázlat: név és alap szöveg
class _MqItem {
  const _MqItem(this.name, this.base);

  final String name;
  final String base;
}

// bal felső értesítés, 1.5 mp-ig látszik
class _Note {
  const _Note(this.id, this.text);

  final int id;
  final String text;
}

class VimEditor extends StatefulWidget {
  const VimEditor({
    super.key,
    required this.drive,
    this.focus,
    this.onChanged,
    this.passKeys,
  });

  final DriveClient drive;
  // a munkaterület adja a fókuszt (asztal); nélküle saját fókusz van
  final FocusNode? focus;
  // állapotváltozás után hívódik (a munkaterület a globális vim-sávot frissíti)
  final VoidCallback? onChanged;
  // igaz esetén a billentyű a munkaterülethez megy (pl. Ctrl+W után)
  final bool Function()? passKeys;

  @override
  State<VimEditor> createState() => VimEditorState();
}

class VimEditorState extends State<VimEditor> {
  static const double _fontSize = 16;
  static const double _lineHeight = 1.5;
  static const double _gutterWidth = 48;
  static const double _indentStep = 12; // egy blokk-szint behúzása

  late final FocusNode _focus = widget.focus ?? FocusNode();
  final List<GlobalKey> _rowKeys = []; // soronkénti kulcs, görgetéshez
  final ScrollController _scroll = ScrollController(); // scrolloff-hoz
  final GlobalKey _viewKey = GlobalKey(); // a görgethető nézet, a mérése miatt

  List<String> _lines = [""];
  List<bool> _sec = [false]; // fejléc-e a sor (szekció neve), a szövegen kívül
  List<int> _lvl = [0]; // a sor blokk-szintje (mélysége)
  int _row = 0;
  int _col = 0;
  // a kurzor a `}` során van: ilyenkor _row a fejléc, amelynek a blokkját zárja
  bool _onClose = false;
  _Mode _mode = _Mode.normal;
  String _pending = "";
  String _count = ""; // darabszám a parancs előtt (pl. 10h)
  int _pendingN = 1; // a függőben lévő parancs (d/y) darabszáma
  int? _anchor; // vizuális módban a kijelölés kezdősora
  List<String> _register = [];
  List<bool> _regSec = [];
  List<int> _regLvl = [];
  // visual ms: névbekérés a képernyő közepén
  bool _nameMode = false;
  String _nameBuf = "";
  int _nameFrom = 0;
  int _nameTo = 0;
  // régi (v1) napló: a backup-hoz szükséges nyers tartalom, és hogy még át kell-e alakítani
  String? _legacyJournal;
  String? _legacyQtask;
  bool _legacyPending = false;
  int? _pressRow; // egérrel lenyomott sor (húzáshoz), null ha nincs lenyomva
  bool _pressDrag = false; // volt-e húzás a lenyomás óta

  // mq / mw / értesítések
  final List<_MqItem> _mq = []; // a legrégebbi van elöl
  bool _mqInput = false; // mq beviteli mód
  String _mqBuf = "";
  int _mqPos = 0; // a kurzor helye a beírt szövegben
  bool _mwOpen = false; // mw ablak látszik
  bool _mwFocus = false; // a kurzor az mw-ben van (a szöveg kurzora ilyenkor rejtve)
  int _mwSel = 0; // kijelölt elem a megjelenítési sorrendben (0 = legfrissebb)
  final GlobalKey _mwKey = GlobalKey(); // kijelölt mw elem, görgetéshez
  final GlobalKey _mwPanelKey = GlobalKey(); // a mw panel, a mérése miatt
  Set<int> _narrowRows = {}; // a panel alá eső sorok, ezek előbb törnek
  final List<_Note> _notes = [];
  int _noteId = 0;

  // perzisztencia: betöltés után mentünk, betöltési hiba esetén soha
  bool _loaded = false;
  String? _loadError;
  String? _saveError; // utolsó mentési hiba, amíg nincs sikeres mentés
  Timer? _saveTimer;
  Future<bool> _saveChain = Future.value(true); // a mentések sorban futnak
  String _savedJournal = "";

  // parancssor (":"), a státuszsorban jelenik meg
  bool _cmdMode = false;
  String _cmdBuf = "";
  // hibás parancs: a státuszsor bal oldalán látszik, új parancs kezdésekor törlődik
  String? _cmdError;
  // :wa számláló (appdata/wa.bin). null, amíg nincs betöltve, így nem írjuk felül.
  int? _waCount;

  @override
  void initState() {
    super.initState();
    _load();
    _loadWa();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_loaded) _save(); // kilépéskor az utolsó változást is elmentjük
    if (widget.focus == null) _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---- állapot segédek ----

  int get _maxCol {
    final len = _lines[_row].length;
    if (_mode == _Mode.insert) return len;
    return len == 0 ? 0 : len - 1;
  }

  void _clamp() {
    _row = _row.clamp(0, _lines.length - 1);
    _col = _col.clamp(0, _maxCol);
  }

  void _enterInsert([int? col]) {
    _mode = _Mode.insert;
    if (col != null) _col = col;
  }

  void _enterNormal() {
    _mode = _Mode.normal;
    _pending = "";
    if (_col > 0) _col--;
  }

  // ---- blokkok ----
  // Egy sor blokkja a szintje. A fejléc (szekció) a szülő blokkban áll, a tartalma
  // a fejléc alatt, eggyel beljebb (szint + 1) lévő sorok, amíg szint nem kisebb.

  // A sor blokkja (-1 = a fájl egésze): az első előtte lévő, nála kisebb szintű sor.
  int _blockOf(int r) {
    for (var j = r - 1; j >= 0; j--) {
      if (_lvl[j] < _lvl[r]) return j;
    }
    return -1;
  }

  // Egy fejléc blokkja az első utána következő, nem mélyebb sornál ér véget (kizárva).
  int _blockEnd(int h) {
    var j = h + 1;
    while (j < _lines.length && _lvl[j] > _lvl[h]) {
      j++;
    }
    return j;
  }

  // a `}` pozíciókódja (a sorok 0-tól indexelve, így ez negatív)
  int _closeCode(int h) => -2 - h;

  // Minden fejléchez a `}` helye: a blokk utolsó sora után. Kulcs = az a sor, amely után
  // a `}` áll; a belsőbb blokk `}`-je van elöl.
  Map<int, List<int>> _closeMap() {
    final m = <int, List<int>>{};
    final open = <int>[]; // fejlécek, amelyek blokkja még tart
    void shut(int h, int end) => (m[end - 1] ??= []).add(h);
    for (var j = 0; j < _lines.length; j++) {
      while (open.isNotEmpty && _lvl[open.last] >= _lvl[j]) {
        shut(open.removeLast(), j);
      }
      if (_sec[j]) open.add(j);
    }
    while (open.isNotEmpty) {
      shut(open.removeLast(), _lines.length);
    }
    return m;
  }

  // a blokk pozíciói: a közvetlen sorai, a végén a `}` (a fájl egészének nincs)
  List<int> _blockSeq(int b) {
    final seq = <int>[];
    final want = b < 0 ? 0 : _lvl[b] + 1;
    for (var j = b < 0 ? 0 : b + 1; j < _lines.length; j++) {
      if (b >= 0 && _lvl[j] <= _lvl[b]) break;
      if (_lvl[j] == want) seq.add(j);
    }
    if (b >= 0) seq.add(_closeCode(b));
    return seq;
  }

  // insert módban a nyilak: a saját blokkon belül. A `}`-re nem lépnek.
  void _blockStep(int dir) {
    final seq = _blockSeq(_blockOf(_row));
    final i = seq.indexOf(_row);
    if (i < 0) return;
    final j = i + dir;
    final t = seq[j < 0 ? 0 : (j >= seq.length ? seq.length - 1 : j)];
    if (t < 0) return;
    _row = t;
    _col = 0;
  }

  // normál módban a j/k és a nyilak: egy lépés az összes pozíción át (sorok és `}`-k)
  void _flatStep(int dir) {
    final m = _closeMap();
    final seq = <int>[];
    for (var j = 0; j < _lines.length; j++) {
      seq.add(j);
      for (final h in m[j] ?? const <int>[]) {
        seq.add(_closeCode(h));
      }
    }
    final p = _onClose ? _closeCode(_row) : _row;
    final i = seq.indexOf(p);
    if (i < 0) return;
    final j = i + dir;
    final t = seq[j < 0 ? 0 : (j >= seq.length ? seq.length - 1 : j)];
    if (t < 0) {
      _row = -2 - t;
      _onClose = true;
      _col = 0;
    } else {
      _row = t;
      _onClose = false;
    }
  }

  // `}` állapotban: `o` a blokk után, a blokk szintjén nyit új sort
  void _openAfterClose() {
    final h = _row;
    final e = _blockEnd(h);
    _insertLine(e, "", false, _lvl[h]);
    _row = e;
    _col = 0;
    _onClose = false;
    _enterInsert();
  }

  // a `}`-n csak lépni és új sort nyitni lehet; más billentyű a `}`-n marad
  void _closeKey(String? ch) {
    switch (ch) {
      case "j":
        _flatStep(1);
        break;
      case "k":
        _flatStep(-1);
        break;
      case "o":
        _openAfterClose();
        break;
      case ":":
        _onClose = false;
        _cmdMode = true;
        _cmdBuf = "";
        _cmdError = null;
        break;
    }
  }

  // J/K: a sor (és a mélyebb sorai, azaz a blokkja) a szomszédos testvére fölé/alá kerül
  void _moveUnit(int dir) {
    final r = _row;
    final e = _blockEnd(r);
    if (dir > 0) {
      if (e >= _lines.length || _lvl[e] != _lvl[r]) return;
      final e2 = _blockEnd(e);
      _swapAdjacent(r, e, e2);
      _row = r + (e2 - e);
    } else {
      var p = r - 1;
      while (p >= 0 && _lvl[p] > _lvl[r]) {
        p--;
      }
      if (p < 0 || _lvl[p] != _lvl[r]) return;
      _swapAdjacent(p, r, e);
      _row = p;
    }
    _col = 0;
  }

  // [a,b) és [b,c) felcserélése (a két tartomány szintje változatlan)
  void _swapAdjacent(int a, int b, int c) {
    List<T> reorder<T>(List<T> l) => [...l.sublist(b, c), ...l.sublist(a, b)];
    _lines.replaceRange(a, c, reorder(_lines));
    _sec.replaceRange(a, c, reorder(_sec));
    _lvl.replaceRange(a, c, reorder(_lvl));
  }

  // g a fejlécen: insert módba a szekció saját blokkjának első sorába
  void _enterSectionBody() {
    final lvl = _lvl[_row];
    final next = _row + 1;
    if (next >= _lines.length || _lvl[next] <= lvl) {
      _insertLine(next, "", false, lvl + 1);
    }
    _row = next;
    _col = 0;
    _enterInsert();
  }

  // ms: a sor szövege lesz a szekció neve; a kurzor az új (üres) tartalmi sorba kerül
  void _makeSection(int row) {
    final name = _lines[row].trim();
    if (name.isEmpty) {
      _notify("Üres sorból nem lehet szekció");
      return;
    }
    if (_sec[row]) {
      _notify("Ez már szekció");
      return;
    }
    final d = _lvl[row];
    _lines[row] = name;
    _sec[row] = true;
    _insertLine(row + 1, "", false, d + 1);
    _row = row + 1;
    _col = 0;
    _notify("Szekció: $name");
  }

  // mq Enter: a panel elemének neve lesz a szekció, az alap szövege a tartalma.
  // Az elem törlődik a listából.
  void _mwInsert() {
    if (_mq.isEmpty) return;
    _mwSel = _mwSel.clamp(0, _mq.length - 1);
    final item = _mwList[_mwSel];
    _mwFocus = false;
    final row = _row;
    final d = _lvl[row];
    if (_lines[row].trim().isEmpty && !_sec[row]) {
      _lines[row] = item.name;
      _sec[row] = true;
    } else {
      _insertLine(row, item.name, true, d);
    }
    final head = _row + 1;
    _insertLine(head, item.base, false, d + 1);
    _mq.removeWhere((e) => e.name == item.name);
    _row = head;
    _col = item.base.length;
    _mwSel = _mq.isEmpty ? 0 : _mwSel.clamp(0, _mq.length - 1);
  }

  // visual ms után: a kijelölt sorok (mozgatva, nem másolva) új szekció tartalma lesz,
  // a szekció a kijelölés helyén, a kijelölés szintjén áll.
  void _moveSelectionToSection(String name, int from, int to) {
    final d = _lvl[from];
    var minL = _lvl[from];
    for (var i = from; i <= to; i++) {
      if (_lvl[i] < minL) minL = _lvl[i];
    }
    final texts = _lines.sublist(from, to + 1);
    final secs = _sec.sublist(from, to + 1);
    final lvls = _lvl.sublist(from, to + 1);
    _removeWithLift(from, to);
    _insertLine(from, name, true, d);
    for (var i = 0; i < texts.length; i++) {
      _insertLine(from + 1 + i, texts[i], secs[i], lvls[i] - minL + d + 1);
    }
    _row = from;
    _col = 0;
  }

  // Szint a beillesztéshez: az `at` előtti sor blokkjának tartalma
  int _targetLvl(int at) {
    if (at <= 0 || _lines.isEmpty) return 0;
    final above = at - 1 < _lines.length ? at - 1 : _lines.length - 1;
    return _lvl[above] + (_sec[above] ? 1 : 0);
  }

  // A fa szabálya: a sor szintje legfeljebb az előző sor szintje + 1 (és csak
  // fejléc után nőhet). Minden változás után ezzel állnak helyre a szintek.
  void _normalizeLevels() {
    if (_lines.isEmpty) return;
    if (_lvl[0] != 0) _lvl[0] = 0;
    for (var i = 1; i < _lines.length; i++) {
      if (_lvl[i] < 0) _lvl[i] = 0;
      final cap = _lvl[i - 1] + (_sec[i - 1] ? 1 : 0);
      if (_lvl[i] > cap) _lvl[i] = cap;
    }
  }

  // ---- szerkesztés ----

  void _insertText(String t) {
    final s = _lines[_row];
    _lines[_row] = s.substring(0, _col) + t + s.substring(_col);
    _col += t.length;
  }

  // Enter: a blokk tartománya bővül. Fejléc után a tartalom első sora (szint + 1).
  void _newline() {
    final s = _lines[_row];
    final head = s.substring(0, _col);
    final tail = s.substring(_col);
    final d = _lvl[_row];
    final wasSec = _sec[_row];
    _lines[_row] = head;
    _insertLine(_row + 1, tail, false, wasSec ? d + 1 : d);
    _row++;
    _col = 0;
  }

  void _backspace() {
    // fejléc elején: csak üres sor fölé mozog (az üres sor eltűnik), szöveg fölé nem
    if (_col == 0 && _row > 0 && _sec[_row]) {
      if (_lines[_row - 1].trim().isEmpty) {
        _removeLines(_row - 1, _row - 1);
        _row--;
      }
      return;
    }
    if (_col > 0) {
      final s = _lines[_row];
      _lines[_row] = s.substring(0, _col - 1) + s.substring(_col);
      _col--;
    } else if (_row > 0) {
      final prev = _lines[_row - 1];
      _lines[_row - 1] = prev + _lines[_row];
      _removeLines(_row, _row);
      _row--;
      _col = prev.length;
    }
  }

  void _deleteChar() {
    final s = _lines[_row];
    if (s.isEmpty) return;
    _lines[_row] = s.substring(0, _col) + s.substring(_col + 1);
  }

  // Sorok törlése. Törölt fejléc: a tartalma a fölötte lévő blokkhoz csatlakozik
  // (a szintje eggyel csökken).
  void _deleteLines(int from, int to) {
    _register = _lines.sublist(from, to + 1);
    _regSec = _sec.sublist(from, to + 1);
    _regLvl = _lvl.sublist(from, to + 1);
    _removeWithLift(from, to);
    if (_lines.isEmpty) _insertLine(0, "");
    _row = from;
    _col = 0;
  }

  void _yankLines(int from, int to) {
    _register = _lines.sublist(from, to + 1);
    _regSec = _sec.sublist(from, to + 1);
    _regLvl = _lvl.sublist(from, to + 1);
  }

  // kijelölés másolása a rendszer vágólapjára (sorok, \n-nel), értesítéssel.
  // Csak vizuálisban hívható. A belső regiszterbe nem megy.
  void _copySystem() => _copyRange(_selFrom, _selTo);

  void _copyRange(int from, int to) {
    final text = _lines.sublist(from, to + 1).join("\n");
    Clipboard.setData(ClipboardData(text: text));
    _notify("Kimásolva a rendszer vágólapra");
  }

  // vágólap szövege sorokra bontva (a végi sortörés nem számít új sornak)
  List<String> _clipLines(String t) {
    var s = t.replaceAll("\r\n", "\n");
    if (s.endsWith("\n")) s = s.substring(0, s.length - 1);
    return s.split("\n");
  }

  // sorok beszúrása az `at` helyre (a cél szintjén), a kurzor az első beszúrt sorra kerül
  void _pasteLines(List<String> ls, int at) {
    final lvl = _targetLvl(at);
    for (var i = 0; i < ls.length; i++) {
      _insertLine(at + i, ls[i], false, lvl);
    }
    _row = at;
    _col = 0;
  }

  // INSERT módban: a kurzornál szúrja be; több sornál a kurzor utáni rész az utolsó sorhoz kerül
  void _insertClipText(List<String> ls) {
    if (ls.length == 1) {
      _insertText(ls.first);
      return;
    }
    final s = _lines[_row];
    final head = s.substring(0, _col);
    final tail = s.substring(_col);
    final lvl = _lvl[_row];
    _lines[_row] = head + ls.first;
    for (var i = 1; i < ls.length; i++) {
      final last = i == ls.length - 1;
      _insertLine(_row + i, last ? ls[i] + tail : ls[i], false, lvl);
    }
    _row += ls.length - 1;
    _col = ls.last.length;
  }

  // Ctrl+V: a vágólap beillesztése. INSERT: a kurzornál; VISUAL: a kijelölés helyére;
  // NORMAL: a sor alá. Az aszinkron olvasás után alkalmazza a változást.
  Future<void> _pasteClipboard() async {
    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (t == null || t.isEmpty || !mounted || !_loaded) return;
    setState(() {
      final ls = _clipLines(t);
      if (_mode == _Mode.insert) {
        _insertClipText(ls);
      } else if (_mode == _Mode.visual) {
        final from = _selFrom;
        _removeWithLift(_selFrom, _selTo);
        _exitVisual();
        _pasteLines(ls, from);
      } else {
        _pasteLines(ls, _row + 1);
      }
      _clamp();
      _normalizeLevels();
    });
    _ensureVisible();
    _scheduleSave();
    widget.onChanged?.call();
  }

  // p / P: a belső regiszter sorai a cél szintjéhez igazodnak (a relatív szintek megmaradnak)
  void _paste(int at) {
    if (_register.isEmpty) return;
    final target = _targetLvl(at);
    final delta = target - _regLvl[0];
    for (var i = 0; i < _register.length; i++) {
      final raw = _regLvl[i] + delta;
      _insertLine(at + i, _register[i], _regSec[i], raw < 0 ? 0 : raw);
    }
    _row = at;
    _col = 0;
  }

  int _firstNonBlank() {
    final s = _lines[_row];
    var c = 0;
    while (c < s.length && _isSpace(s[c])) {
      c++;
    }
    return c < s.length ? c : 0;
  }

  // vizuális mód kijelölés-tartománya (csak vizuálisban hívható)
  int get _selFrom => _anchor! < _row ? _anchor! : _row;
  int get _selTo => _anchor! > _row ? _anchor! : _row;

  void _exitVisual() {
    _mode = _Mode.normal;
    _anchor = null;
  }

  // ---- sorok ----
  // Minden sorváltozás ezeken megy, hogy a három lista hossza egyezzen.

  void _insertLine(int at, String text, [bool sec = false, int lvl = 0]) {
    _lines.insert(at, text);
    _sec.insert(at, sec);
    _lvl.insert(at, lvl);
  }

  void _removeLines(int from, int to) {
    _lines.removeRange(from, to + 1);
    _sec.removeRange(from, to + 1);
    _lvl.removeRange(from, to + 1);
  }

  // Törlés fejléc-szabállyal: a törölt fejlécek után a tartalom, ami a törölt rész után
  // következik, eggyel kisebb szintet kap minden törölt fejléc után.
  void _removeWithLift(int from, int to) {
    final lift = List<int>.filled(_lines.length, 0);
    for (var h = from; h <= to; h++) {
      if (!_sec[h]) continue;
      for (var j = to + 1; j < _lines.length && _lvl[j] > _lvl[h]; j++) {
        lift[j]++;
      }
    }
    for (var j = to + 1; j < _lines.length; j++) {
      final nl = _lvl[j] - lift[j];
      _lvl[j] = nl < 0 ? 0 : nl;
    }
    _removeLines(from, to);
  }

  // ---- szó mozgás (csak soron belül) ----

  bool _isSpace(String c) => c == " " || c == "\t";

  void _wordForward() {
    final s = _lines[_row];
    var c = _col;
    while (c < s.length && !_isSpace(s[c])) {
      c++;
    }
    while (c < s.length && _isSpace(s[c])) {
      c++;
    }
    _col = c;
  }

  void _wordBack() {
    final s = _lines[_row];
    var c = _col - 1;
    while (c > 0 && _isSpace(s[c])) {
      c--;
    }
    while (c > 0 && !_isSpace(s[c - 1])) {
      c--;
    }
    _col = c < 0 ? 0 : c;
  }

  // ---- billentyű kezelés ----

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final hk = HardwareKeyboard.instance;
    if (widget.passKeys?.call() ?? false) return KeyEventResult.ignored;
    // Ctrl+C / Ctrl+V: a szerkesztő vágólapja. Visualban a Ctrl+C másol, a többi Ctrl-kombináció a munkaterületé.
    if (hk.isControlPressed && !hk.isAltPressed && _isClipboardKey(event)) {
      if (!_loaded || _cmdMode || _mqInput || _mwFocus || _nameMode) return KeyEventResult.ignored;
      final copy = event.logicalKey == LogicalKeyboardKey.keyC;
      if (copy && _mode != _Mode.visual) return KeyEventResult.ignored;
      if (copy) {
        setState(() {
          _copySystem();
          _exitVisual();
          _clamp();
        });
      } else {
        _pasteClipboard();
      }
      return KeyEventResult.handled;
    }
    // Alt és Ctrl kombinációk a munkaterületé (lapok, ablakok, választó)
    if (hk.isAltPressed || hk.isControlPressed) return KeyEventResult.ignored;
    if (!_loaded) return KeyEventResult.handled; // betöltés előtt nem írunk
    setState(() {
      final wasClose = _onClose;
      _onClose = false;
      if (_cmdMode) {
        _handleCmd(event);
      } else if (_nameMode) {
        _handleName(event);
      } else if (_mqInput) {
        _handleMq(event);
      } else if (_mwFocus) {
        _handleMw(event);
      } else {
        switch (_mode) {
          case _Mode.insert:
            _handleInsert(event);
          case _Mode.visual:
            _handleVisual(event);
          case _Mode.normal:
            _handleNormal(event, wasClose);
        }
      }
      _clamp();
      _normalizeLevels();
    });
    _ensureVisible();
    _scheduleSave();
    widget.onChanged?.call();
    return KeyEventResult.handled;
  }

  bool _isClipboardKey(KeyEvent event) =>
      event.logicalKey == LogicalKeyboardKey.keyC ||
      event.logicalKey == LogicalKeyboardKey.keyV;

  void _handleInsert(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      // üres nevű fejléc Esc-re megszűnik (a tartalma a fölötte lévő blokkhoz csatlakozik)
      if (_sec[_row] && _lines[_row].trim().isEmpty) {
        _enterNormal();
        _deleteLines(_row, _row);
        return;
      }
      _enterNormal();
    } else if (key == LogicalKeyboardKey.backspace) {
      _backspace();
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _newline();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _col--;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _col++;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _blockStep(-1);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _blockStep(1);
    } else {
      final ch = event.character;
      if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 0x20) {
        _insertText(ch);
      }
    }
  }

  void _handleNormal(KeyEvent event, bool onClose) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      _flatStep(-1);
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _flatStep(1);
      return;
    }
    if (onClose) {
      _onClose = true; // alapból a `}` marad a kurzoron
      _closeKey(key == LogicalKeyboardKey.escape ? null : event.character);
      return;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _col--;
      return;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _col++;
      return;
    }
    if (key == LogicalKeyboardKey.escape) {
      _pending = "";
      _count = "";
      return;
    }

    final ch = event.character;
    if (ch == null || ch.isEmpty) return;

    // darabszám: 10h, 3j, 5dd ...
    if (_pending.isEmpty &&
        RegExp(r"^[0-9]$").hasMatch(ch) &&
        !(ch == "0" && _count.isEmpty)) {
      _count += ch;
      return;
    }
    final given = _count.isNotEmpty;
    final n = int.tryParse(_count) ?? 1;
    _count = "";

    // kétkarakteres parancsok: dd, yy
    if (_pending.isNotEmpty) {
      final p = _pending;
      final last = (_row + _pendingN - 1).clamp(0, _lines.length - 1);
      _pending = "";
      if (p == "d" && ch == "d") _deleteLines(_row, last);
      if (p == "y" && ch == "y") _yankLines(_row, last);
      if (p == "m" && ch == "s") _makeSection(_row);
      if (p == "m" && ch == "q") _startMq();
      if (p == "m" && ch == "w") _toggleMw();
      if (p == "c" && ch == "v") _pasteClipboard();
      // SZÍNEK: ideiglenesen kikapcsolva
      // if (p == "c" && ch == "w") _wrap("</c>", "");
      // if (p == "c" && colorKeys.containsKey(ch)) {
      //   _wrap("<c:${colorKeys[ch]}>", "");
      // }
      return;
    }

    switch (ch) {
      case ":":
        _cmdMode = true;
        _cmdBuf = "";
        _cmdError = null;
        break;
      case "h":
        _col -= n;
        break;
      case "l":
        _col += n;
        break;
      case "j":
        for (var i = 0; i < n; i++) {
          _flatStep(1);
        }
        break;
      case "k":
        for (var i = 0; i < n; i++) {
          _flatStep(-1);
        }
        break;
      case "J":
        _moveUnit(1);
        break;
      case "K":
        _moveUnit(-1);
        break;
      case "g": // fejlécen: a szekció saját blokkjába
        if (_sec[_row]) _enterSectionBody();
        break;
      case "0":
        _col = 0;
        break;
      case "\$":
        _col = _lines[_row].length;
        break;
      case "w":
        for (var i = 0; i < n; i++) {
          _wordForward();
        }
        break;
      case "b":
        for (var i = 0; i < n; i++) {
          _wordBack();
        }
        break;
      case "G":
        _row = given ? n - 1 : _lines.length - 1;
        break;
      case "x":
        for (var i = 0; i < n; i++) {
          _deleteChar();
          _clamp();
        }
        break;
      case "_":
        _col = _firstNonBlank();
        break;
      case "d":
        _pending = "d";
        _pendingN = n;
        break;
      case "y":
        _pending = "y";
        _pendingN = n;
        break;
      case "m":
        _pending = "m"; // mq: vázlat, mw: vázlatlista
        break;
      case "c": // cv: beillesztés a rendszer vágólapjáról (vizuálban: c a kijelölést másolja)
        _pending = "c";
        break;
      case "p":
        _paste(_row + 1);
        break;
      case "P":
        _paste(_row);
        break;
      case "v":
        _mode = _Mode.visual;
        _anchor = _row;
        break;
      case "i":
        _enterInsert();
        break;
      case "a":
        _enterInsert(_col + 1);
        break;
      case "A":
        _enterInsert(_lines[_row].length);
        break;
      case "I":
        _enterInsert(0);
        break;
      case "o":
        _insertLine(_row + 1, "", false, _lvl[_row] + (_sec[_row] ? 1 : 0));
        _row++;
        _col = 0;
        _enterInsert();
        break;
      case "O":
        _insertLine(_row, "", false, _lvl[_row]);
        _col = 0;
        _enterInsert();
        break;
    }
  }

  // ---- beszúrás segédek (ms: szakasz, mc: kódblokk) ----

  // SZÍNEK: ideiglenesen kikapcsolva, nincs használva
  // void _wrap(String before, String after) {
  //   final s = _lines[_row];
  //   _lines[_row] = s.substring(0, _col) + before + after + s.substring(_col);
  //   _col += before.length;
  //   _mode = _Mode.insert;
  // }

  void _handleVisual(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _exitVisual();
      return;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _row--;
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _row++;
      return;
    }

    final ch = event.character;
    if (ch == null || ch.isEmpty) return;

    if (_pending == "m") {
      _pending = "";
      if (ch == "s") _startNameInput();
      return;
    }

    switch (ch) {
      case "j":
        _row++;
        break;
      case "k":
        _row--;
        break;
      case "m":
        _pending = "m";
        break;
      case "y":
        _yankLines(_selFrom, _selTo);
        _exitVisual();
        break;
      case "c": // rendszer vágólapra másol
        _copySystem();
        _exitVisual();
        break;
      case "d":
        _deleteLines(_selFrom, _selTo);
        _exitVisual();
        break;
      case "v":
        _exitVisual();
        break;
    }
  }

  // visual ms: névbekérés a képernyő közepén; a kijelölés a névvel együtt mozog
  void _startNameInput() {
    _nameFrom = _selFrom;
    _nameTo = _selTo;
    _nameBuf = "";
    _nameMode = true;
  }

  void _handleName(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _nameMode = false;
      _exitVisual();
      return;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      final name = _nameBuf.trim();
      if (name.isEmpty) {
        _notify("Név kötelező");
        return;
      }
      _nameMode = false;
      _exitVisual();
      _moveSelectionToSection(name, _nameFrom, _nameTo);
      return;
    }
    if (key == LogicalKeyboardKey.backspace) {
      if (_nameBuf.isNotEmpty) {
        _nameBuf = _nameBuf.substring(0, _nameBuf.length - 1);
      }
      return;
    }
    final ch = event.character;
    if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 0x20) {
      _nameBuf += ch;
    }
  }

  Widget _buildNameBox(ColorScheme cs) {
    final style = GoogleFonts.inter(
      fontSize: _fontSize,
      height: _lineHeight,
      color: cs.onSurface,
    );
    return Center(
      child: Container(
        width: 360,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kAccent),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Szekció neve", style: style.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            Text("$_nameBuf|", style: style),
          ],
        ),
      ),
    );
  }

  GlobalKey _keyFor(int i) {
    while (_rowKeys.length <= i) {
      _rowKeys.add(GlobalKey());
    }
    return _rowKeys[i];
  }

  // ---- egér: kattintás a sorra, húzás = vizuális (sor) kijelölés ----

  // a képernyőpont alatti sor indexe, null ha egyik sor alatt sincs
  int? _rowAt(Offset global) {
    for (var i = 0; i < _lines.length; i++) {
      final rb = _keyFor(i).currentContext?.findRenderObject();
      if (rb is! RenderBox || !rb.hasSize) continue;
      final top = rb.localToGlobal(Offset.zero).dy;
      if (global.dy >= top && global.dy < top + rb.size.height) return i;
    }
    return null;
  }

  // a képernyőpont alatti karakter oszlopa a sorban (a sor szövegét a sor kirajzolásához mérjük)
  int _colAt(int i, Offset global) {
    final rb = _keyFor(i).currentContext!.findRenderObject()! as RenderBox;
    final origin = rb.localToGlobal(Offset.zero);
    final indentPx = _lvl[i] * _indentStep;
    final x = global.dx - origin.dx - _gutterWidth - indentPx;
    final y = global.dy - origin.dy;
    final textW = rb.size.width - _gutterWidth - indentPx;
    final tp = TextPainter(
      text: TextSpan(
        text: _lines[i],
        style: GoogleFonts.inter(
          fontSize: _fontSize,
          height: _lineHeight,
          fontWeight: _sec[i] ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: textW < 1 ? 1.0 : textW);
    return tp
        .getPositionForOffset(Offset(x < 0 ? 0.0 : x, y < 0 ? 0.0 : y))
        .offset;
  }

  // A jobb klikk menü elemei. Új művelet: új elem a listában.
  // A kijelölés: vizuálban a kijelölt sorok, egyébként az aktuális sor.
  List<({String label, VoidCallback run})> _menuItems() {
    final visual = _mode == _Mode.visual;
    final from = visual ? _selFrom : _row;
    final to = visual ? _selTo : _row;
    return [
      (
        label: "Másolás",
        run: () {
          setState(() {
            _copyRange(from, to);
            if (visual) _exitVisual();
            _clamp();
          });
        },
      ),
      (
        label: "Kivágás",
        run: () {
          setState(() {
            _copyRange(from, to);
            if (visual) _exitVisual();
            _deleteLines(from, to);
            _clamp();
          });
        },
      ),
      (label: "Beillesztés", run: () => _pasteClipboard()),
      (
        label: "Szekció",
        run: () {
          setState(() {
            if (visual) {
              _startNameInput();
            } else {
              _makeSection(_row);
            }
          });
        },
      ),
    ];
  }

  // jobb klikk: helyi menü a _menuItems listából
  Future<void> _showContextMenu(Offset pos) async {
    if (!_loaded || _cmdMode || _mqInput || _mwFocus) return;
    final items = _menuItems();
    final choice = await showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: [
        for (var k = 0; k < items.length; k++)
          PopupMenuItem(value: k, child: Text(items[k].label)),
      ],
    );
    if (!mounted) return;
    _focus.requestFocus();
    if (choice != null) items[choice].run();
  }

  void _onPointerDown(PointerDownEvent e) {
    if (e.buttons & kSecondaryButton != 0) {
      _showContextMenu(e.position);
      return;
    }
    if (e.buttons & kPrimaryButton == 0) return;
    if (!_loaded || _cmdMode || _mqInput || _mwFocus) return;
    final i = _rowAt(e.position);
    if (i == null) return;
    _focus.requestFocus();
    setState(() {
      _pressRow = i;
      _pressDrag = false;
      if (_mode == _Mode.visual) _exitVisual();
      _onClose = false;
      _row = i;
      _col = _colAt(i, e.position);
      _clamp();
    });
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_pressRow == null || e.buttons & kPrimaryButton == 0) return;
    final i = _rowAt(e.position);
    if (i == null) return;
    // ugyanabba a sorba húzva nincs kijelölés
    if (!_pressDrag && i == _pressRow) return;
    setState(() {
      _pressDrag = true;
      if (_mode != _Mode.visual) {
        _mode = _Mode.visual;
        _anchor = _pressRow;
      }
      _row = i;
      _clamp();
    });
    _ensureVisible();
  }

  void _endPress() {
    _pressRow = null;
    _pressDrag = false;
  }

  // scrolloff = 5: a kurzortól 5 sorral fölfelé és lefelé is látszania kell a sornak
  // a panel fölötti (átfedő) sorok jobb széle a panel előtt végződik
  void _updateNarrowRows([int depth = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final next = <int>{};
      final panel = _mwPanelKey.currentContext?.findRenderObject();
      if (_mwOpen && panel is RenderBox && panel.hasSize) {
        // csak az alap (kPanelBaseRows sornyi) rész alá eső sorok törnek,
        // a panel felfelé növesztett része nem
        final baseTop = panel.localToGlobal(Offset.zero).dy +
            panel.size.height -
            kPanelBaseRows * 28.0 -
            12;
        for (var i = 0; i < _lines.length; i++) {
          final rb = _keyFor(i).currentContext?.findRenderObject();
          if (rb is! RenderBox || !rb.hasSize) continue;
          final y = rb.localToGlobal(Offset.zero).dy;
          if (y + rb.size.height > baseTop) next.add(i);
        }
      }
      final changed = next.length != _narrowRows.length ||
          !next.every(_narrowRows.contains);
      if (changed) {
        setState(() => _narrowRows = next);
        if (depth < 3) _updateNarrowRows(depth + 1);
      }
    });
  }

  void _ensureVisible() {
    _updateNarrowRows();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToMargin();
      final mctx = _mwKey.currentContext;
      if (_mwFocus && mctx != null) {
        Scrollable.ensureVisible(mctx, duration: Duration.zero);
      }
    });
  }

  // scrolloff: a kurzortól 5 sornak látszania kell felül és alul is (ahol van sor).
  // A nézet csak akkor mozog, ha a határsor kilógna; a kurzor mozgása iránya nem számít.
  void _scrollToMargin([int depth = 0]) {
    const margin = 5;
    if (!_scroll.hasClients) return;
    final view = _viewKey.currentContext?.findRenderObject();
    if (view is! RenderBox || !view.hasSize) return;
    final viewTop = view.localToGlobal(Offset.zero).dy;
    final viewBottom = viewTop + view.size.height;

    RenderBox? boxAt(int i) {
      if (i < 0 || i >= _lines.length) return null;
      final rb = _keyFor(i).currentContext?.findRenderObject();
      return rb is RenderBox && rb.hasSize ? rb : null;
    }

    // A távoli sorok nincsenek felépítve (nincs méretük), ezért a közeli, felépített
    // sorokból becsüljük a helyüket: egy ismert sor felső pontja és az átlagos magasság.
    double sum = 0;
    var cnt = 0;
    int? refRow;
    double refTop = 0;
    for (var d = 0; d < _lines.length && (refRow == null || cnt < 20); d++) {
      if (d > 400) break;
      for (final i in [_row - d, _row + d]) {
        final rb = boxAt(i);
        if (rb == null) continue;
        sum += rb.size.height;
        cnt++;
        refRow ??= i;
        if (i == refRow) refTop = rb.localToGlobal(Offset.zero).dy;
      }
    }
    if (refRow == null || cnt == 0) return;
    final avg = sum / cnt;

    double topOf(int i) {
      final rb = boxAt(i);
      if (rb != null) return rb.localToGlobal(Offset.zero).dy;
      return refTop + (i - refRow!) * avg;
    }

    double bottomOf(int i) {
      final rb = boxAt(i);
      return topOf(i) + (rb?.size.height ?? avg);
    }

    var delta = 0.0;
    final upper = (_row - margin).clamp(0, _lines.length - 1);
    final y = topOf(upper);
    if (y < viewTop) delta = y - viewTop;
    if (delta == 0) {
      final lower = (_row + margin).clamp(0, _lines.length - 1);
      final yb = bottomOf(lower);
      if (yb > viewBottom) delta = yb - viewBottom;
    }
    if (delta == 0) return;

    final pos = _scroll.position;
    final target = (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (target != pos.pixels) _scroll.jumpTo(target);
    // a becslés pontatlan lehet: a következő képkockában, a felépült sorok alapján, újra ellenőrizzük
    if (depth < 4) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToMargin(depth + 1);
      });
    }
  }

  // ---- mq: vázlat beviteli mód ----

  void _startMq() {
    _mqInput = true;
    _mqBuf = "";
    _mqPos = 0;
  }

  void _handleMq(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _mqInput = false;
      _mqBuf = "";
      return;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _mqSubmit();
      return;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _mqPos = (_mqPos - 1).clamp(0, _mqBuf.length);
      return;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _mqPos = (_mqPos + 1).clamp(0, _mqBuf.length);
      return;
    }
    if (key == LogicalKeyboardKey.backspace) {
      if (_mqPos > 0) {
        _mqBuf = _mqBuf.substring(0, _mqPos - 1) + _mqBuf.substring(_mqPos);
        _mqPos--;
      }
      return;
    }
    final ch = event.character;
    if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 0x20) {
      _mqBuf = _mqBuf.substring(0, _mqPos) + ch + _mqBuf.substring(_mqPos);
      _mqPos += ch.length;
    }
  }

  // formátum: "Név: alap szöveg" (a név kötelező, az alap szöveg nem)
  void _mqSubmit() {
    final raw = _mqBuf.trim();
    final colon = raw.indexOf(":");
    final name = (colon < 0 ? raw : raw.substring(0, colon)).trim();
    final base = colon < 0 ? "" : raw.substring(colon + 1).trim();
    if (name.isEmpty) {
      _notify("Név kötelező");
      return;
    }
    final replaced = _mq.any((e) => e.name == name);
    _mq.removeWhere((e) => e.name == name);
    _mq.add(_MqItem(name, base));
    _mqInput = false;
    _mqBuf = "";
    _notify(replaced
        ? "$kPanelName frissítve: $name"
        : "$kPanelName mentve: $name");
  }

  // ---- mw: vázlatlista (asztali) ----

  List<_MqItem> get _mwList => _mq.reversed.toList();

  // mw: nyit; ha nyitva van és a kurzor nincs benne, odaviszi; ha benne van, bezár
  void _toggleMw() {
    if (!_mwOpen) {
      _mwOpen = true;
      _mwFocus = true;
      _mwSel = 0;
    } else if (_mwFocus) {
      _mwOpen = false;
      _mwFocus = false;
    } else {
      _mwFocus = true;
    }
  }

  void _mwMove(int d) {
    if (_mq.isEmpty) return;
    _mwSel = (_mwSel + d).clamp(0, _mq.length - 1);
  }

  void _mwDelete() {
    if (_mq.isEmpty) return;
    _mq.removeAt(_mq.length - 1 - _mwSel);
    _mwSel = _mq.isEmpty ? 0 : _mwSel.clamp(0, _mq.length - 1);
    _notify("$kPanelName törölve");
  }

  void _handleMw(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _mwFocus = false;
      _pending = "";
      return;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      _mwInsert();
      return;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _mwMove(1);
      return;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _mwMove(-1);
      return;
    }

    final ch = event.character;
    if (ch == null || ch.isEmpty) return;

    // mw: a m + w sor bezárja az ablakot (ugyanaz, mint kívülről)
    if (_pending == "m") {
      _pending = "";
      if (ch == "w") {
        _mwOpen = false;
        _mwFocus = false;
      }
      return;
    }

    switch (ch) {
      case "j":
        _mwMove(1);
        break;
      case "k":
        _mwMove(-1);
        break;
      case "d":
        _mwDelete();
        break;
      case "m":
        _pending = "m";
        break;
    }
  }

  // ---- parancssor: :q, :wq, :wqa, :qa, :w ----

  void _handleCmd(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _cmdMode = false;
      _cmdBuf = "";
      return;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final cmd = _cmdBuf.trim();
      _cmdMode = false;
      _cmdBuf = "";
      _runCmd(cmd);
      return;
    }
    if (key == LogicalKeyboardKey.backspace) {
      if (_cmdBuf.isEmpty) {
        _cmdMode = false;
      } else {
        _cmdBuf = _cmdBuf.substring(0, _cmdBuf.length - 1);
      }
      return;
    }
    final ch = event.character;
    if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 0x20) {
      _cmdBuf += ch;
    }
  }

  void _runCmd(String cmd) {
    if (cmd.isEmpty) return;
    // kis- és nagybetű nem számít (pl. WQA)
    switch (cmd.toLowerCase()) {
      case "w":
        // a mentés úgyis automatikus, a :w csak mentést indít
        _flushAll();
        break;
      case "q":
      case "qa":
      case "wq":
      case "wqa":
        // mentés automatikus, ezért a w-s változatok is csak kilépnek
        _quit();
        break;
      case "wa":
        // megszokásból gyakran beírt hibás parancs: csak a számláló látszik
        _countWa();
        break;
      default:
        _cmdError = "Nincs ilyen parancs: :$cmd";
    }
  }

  Future<void> _loadWa() async {
    try {
      final s = await widget.drive.read(kWaPath);
      _waCount = s == null ? 0 : (int.tryParse(s.trim()) ?? 0);
    } catch (_) {
      // sikertelen betöltésnél nem írunk, hogy ne vesszen el a régi szám
    }
  }

  Future<void> _countWa() async {
    final n = _waCount;
    if (n == null) {
      _cmdError = "Nincs ilyen parancs: :wa";
      return;
    }
    _waCount = n + 1;
    _cmdError = "${n + 1}";
    try {
      await widget.drive.write(kWaPath, "${n + 1}");
    } catch (_) {}
  }

  // Kilépés csak a mentés után. Ha a mentés nem sikerül, az app nyitva marad,
  // a hiba a képernyőn látszik, így nem vész el semmi.
  Future<void> _quit() async {
    final ok = await _flushAll();
    if (ok) exit(0);
  }

  // ---- perzisztencia: napló és QTask a Drive-on ----

  String _journalJson() => encodeJournal(JournalDoc(
        lines: _lines,
        sec: _sec,
        lvl: _lvl,
        qtask: [for (final e in _mq) {"name": e.name, "base": e.base}],
      ));

  Future<void> _load() async {
    try {
      final [j, q] = await Future.wait([
        widget.drive.read(_journalPath),
        widget.drive.read(_qtaskPath),
      ]);
      if (!mounted) return;
      final doc = decodeJournal(j, q);
      _lines = doc.lines;
      _sec = doc.sec;
      _lvl = doc.lvl;
      _mq
        ..clear()
        ..addAll([for (final e in doc.qtask) _MqItem(e["name"]!, e["base"]!)]);
      _legacyJournal = doc.legacyJournal;
      _legacyQtask = doc.legacyQtask;
      _legacyPending = doc.migrated;
      // régi fájlnál az első mentés (backup + új formátum) azonnal lefut
      _savedJournal = doc.migrated ? "" : _journalJson();
      setState(() {
        _loaded = true;
        if (doc.migrated) {
          _notify("Régi napló átalakítva, a másolat a backup mappában maradt");
        }
      });
      widget.onChanged?.call();
      if (doc.migrated) _flushAll();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    }
  }

  // Változás után 0,8 mp nyugalom, aztán mentés.
  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _save);
  }

  // Sorban futnak, hogy két írás ne előzze meg egymást.
  void _save() {
    _flushAll();
  }

  // Azonnali mentés; a visszatérési érték: sikerült-e (minden írás lement).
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
      await widget.drive.write(_journalPath, j);
      _savedJournal = j;
      if (mounted && _saveError != null) setState(() => _saveError = null);
      return true;
    } catch (e) {
      if (mounted) setState(() => _saveError = "Mentési hiba: $e");
      return false;
    }
  }

  // ---- értesítések: 1.5 mp után eltűnnek ----

  void _notify(String text) {
    final id = ++_noteId;
    _notes.add(_Note(id, text));
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _notes.removeWhere((n) => n.id == id));
    });
  }

  // ---- megjelenítés ----

  @override
  Widget build(BuildContext context) {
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
    final cs = Theme.of(context).colorScheme;
    final closes = _closeMap();
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _focus.requestFocus(),
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  // a szerkesztő teljes szélességű marad, az mw panel fölötte lebeg
                  child: Listener(
                    onPointerDown: _onPointerDown,
                    onPointerMove: _onPointerMove,
                    onPointerUp: (_) => _endPress(),
                    onPointerCancel: (_) => _endPress(),
                    child: ListView(
                      key: _viewKey,
                      controller: _scroll,
                      children: [
                        for (var i = 0; i < _lines.length; i++) ...[
                          _buildRow(i, cs),
                          for (final h in closes[i] ?? const <int>[])
                            _buildClose(h, cs),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_mwOpen)
              Positioned.fill(
                top: 8,
                right: 8,
                bottom: 32,
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: _buildMw(cs),
                ),
              ),
            if (_nameMode) Positioned.fill(child: _buildNameBox(cs)),
            Positioned(right: 8, top: 8, child: _buildNotes(cs)),
            if (_saveError != null)
              Positioned(
                left: 8,
                right: 8,
                bottom: 32,
                child: CopyableError(message: _saveError!),
              ),
          ],
        ),
      ),
    );
  }

  // a fejléc sora végén a `{` (csak megjelenítés, a szöveghez nem tartozik)
  Widget _headerLine(int i, TextStyle base) => Text.rich(
        TextSpan(
          style: base,
          children: [
            TextSpan(text: _lines[i]),
            const TextSpan(text: " {"),
          ],
        ),
      );

  // a blokk `}`-je: a fejléc szintjén, a blokk utolsó sora alatt; nincs sorszáma
  Widget _buildClose(int h, ColorScheme cs) {
    final cur = _onClose && _row == h;
    final base = GoogleFonts.inter(
      fontSize: _fontSize,
      height: _lineHeight,
      color: cs.onSurface,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: _gutterWidth),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: _lvl[h] * _indentStep),
            child: Text(
              "}",
              style: cur
                  ? base.copyWith(
                      color: Colors.black,
                      backgroundColor: kAccent,
                    )
                  : base,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRow(int i, ColorScheme cs) {
    final isCur = i == _row && !_onClose;
    final base = GoogleFonts.inter(
      fontSize: _fontSize,
      height: _lineHeight,
      color: cs.onSurface,
      fontWeight: _sec[i] ? FontWeight.w700 : FontWeight.w400,
    );
    final indentPx = _lvl[i] * _indentStep;
    final num = isCur ? i + 1 : (i - _row).abs();
    final gutterStyle = GoogleFonts.inter(
      fontSize: _fontSize,
      height: _lineHeight,
      color: isCur ? cs.onSurface : cs.onSurfaceVariant,
      fontWeight: isCur ? FontWeight.w700 : FontWeight.w400,
    );

    final selected = _mode == _Mode.visual && i >= _selFrom && i <= _selTo;
    final divider = _dividerLabel(_lines[i]);
    // a sor, ha a szöveg több sorra törik: a számozás mellett pöttyös vonal fut le a következő számig
    final row = LayoutBuilder(
      builder: (context, bc) {
        final wrapped = _isWrapped(
          _lines[i],
          base,
          bc.maxWidth - _gutterWidth - indentPx,
        );
        final content = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _gutterWidth,
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  "$num",
                  textAlign: TextAlign.right,
                  style: gutterStyle,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: indentPx),
                child: divider != null && !(isCur && !_mwFocus)
                    ? _buildDivider(divider, base, cs)
                    : isCur && !_mwFocus
                        ? _buildCursorLine(base)
                        : _sec[i]
                            ? _headerLine(i, base)
                            : Text(_lines[i], style: base),
              ),
            ),
          ],
        );
        if (!wrapped) return content;
        // tördelt sor: pöttyös vonal a számozás alatt, középen, a sor aljáig
        return Stack(
          children: [
            content,
            Positioned(
              left: 0,
              top: _fontSize * _lineHeight,
              bottom: 0,
              width: _gutterWidth,
              child: CustomPaint(
                painter: _DotPainter(
                  cs.onSurfaceVariant,
                  x: _gutterWidth - 16, // a számozás (jobbra igazított) közepe
                ),
              ),
            ),
          ],
        );
      },
    );
    return Container(
      key: _keyFor(i),
      color: selected ? kAccent : null,
      // a panel alá eső sor a panel előtt tördelődik (a szerkesztő szélessége nem változik)
      child: Padding(
        padding: EdgeInsets.only(right: _narrowRows.contains(i) ? 276 : 0),
        child: row,
      ),
    );
  }

  // "---" egyedül: elválasztó; "--- szöveg": elválasztó a szöveggel a közepén. Egyéb: null.
  String? _dividerLabel(String s) {
    if (!s.startsWith("---")) return null;
    if (s.length == 3) return "";
    if (s[3] != " ") return null;
    return s.substring(3).trim();
  }

  Widget _buildDivider(String label, TextStyle base, ColorScheme cs) {
    final rule = Divider(
      height: _fontSize * _lineHeight,
      thickness: 1.5,
      color: cs.outline,
    );
    if (label.isEmpty) return rule;
    return Row(
      children: [
        Expanded(child: rule),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: base.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        Expanded(child: rule),
      ],
    );
  }

  // több sorra törik-e a szöveg az adott szélességben
  bool _isWrapped(String text, TextStyle base, double width) {
    if (text.isEmpty || width < 1) return false;
    final tp = TextPainter(
      text: TextSpan(text: text, style: base),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width);
    return tp.computeLineMetrics().length > 1;
  }

  Widget _buildCursorLine(TextStyle base) {
    final s = _lines[_row];
    final col = _col.clamp(0, s.length);
    final normal = _mode != _Mode.insert;
    final bar = Container(
      width: 2,
      height: (base.fontSize ?? _fontSize) * (base.height ?? _lineHeight),
      color: kAccent,
    );

    // mq beviteli mód: a bevitt szöveg kékes háttérrel, utána a kurzor
    if (_mqInput) {
      // a beírt szöveg a jelenlegi karakter UTÁN kezdődik
      final split = col < s.length ? col + 1 : col;
      final p = _mqPos.clamp(0, _mqBuf.length);
      // üres mezőnél kék, gépelés közben fehér kurzor
      final caret = Container(
        width: 2,
        height: (base.fontSize ?? _fontSize) * (base.height ?? _lineHeight),
        color: _mqBuf.isEmpty ? Colors.blue : Colors.white,
      );
      final hl = base.copyWith(backgroundColor: const Color(0xFF1E3A8A));
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: s.substring(0, split), style: base),
            TextSpan(text: _mqBuf.substring(0, p), style: hl),
            WidgetSpan(alignment: PlaceholderAlignment.middle, child: caret),
            TextSpan(text: _mqBuf.substring(p), style: hl),
            TextSpan(text: s.substring(split), style: base),
          ],
        ),
      );
    }

    // normál módban a teljes karakter zöld blokk, beszúrásban vékony vonal
    final Widget cursor = normal
        ? Container(
            color: kAccent,
            child: Text(
              col < s.length ? s[col] : " ",
              style: base.copyWith(color: Colors.black),
            ),
          )
        : bar;
    final after = normal
        ? (col < s.length ? s.substring(col + 1) : "")
        : s.substring(col);

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: s.substring(0, col), style: base),
          WidgetSpan(alignment: PlaceholderAlignment.middle, child: cursor),
          TextSpan(text: after, style: base),
          if (_sec[_row]) TextSpan(text: " {", style: base),
        ],
      ),
    );
  }

  // mw ablak: a vázlatok, legfrissebb felül; a név fehér félkövér, az alap szöveg szürke
  // QTask panel: legalább kPanelBaseRows sor magas, a kijelölésig felfelé nő
  Widget _buildMw(ColorScheme cs) {
    final list = _mwList;
    final style = GoogleFonts.inter(fontSize: 14, height: 1.4);
    const rowH = 28.0;
    // fókuszban: a kijelöléstől lefelé kPanelBelow elem látszik, a növekedés
    // a lista végén megáll; fókusz nélkül vissza kPanelBaseRows sorra
    var last = _mwSel + kPanelBelow;
    if (last > list.length - 1) last = list.length - 1;
    final shown = _mwFocus
        ? last + 1
        : (list.length < kPanelBaseRows ? list.length : kPanelBaseRows);
    final rows = shown > kPanelBaseRows ? shown : kPanelBaseRows;
    return Material(
      key: _mwPanelKey,
      elevation: 6,
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 260,
        height: rows * rowH + 12,
        padding: const EdgeInsets.all(6),
        child: list.isEmpty
            ? Center(
                child: Text(
                  "Nincsen még $kPanelName",
                  style: style.copyWith(color: Colors.grey),
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < shown; i++)
                      Container(
                        key: _mwFocus && i == _mwSel ? _mwKey : null,
                        height: rowH,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.centerLeft,
                        decoration: _mwFocus && i == _mwSel
                            ? BoxDecoration(
                                color: kAccent,
                                borderRadius: BorderRadius.circular(8),
                              )
                            : null,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              child: Text(
                                "${i + 1}",
                                style: style.copyWith(
                                  fontSize: 11,
                                  color: _mwFocus && i == _mwSel
                                      ? Colors.white70
                                      : Colors.grey,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  style: style,
                                  children: [
                                    TextSpan(
                                      text: list[i].name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    if (list[i].base.isNotEmpty)
                                      TextSpan(
                                        text: ": ${list[i].base}",
                                        style: TextStyle(
                                          color: _mwFocus && i == _mwSel
                                              ? Colors.white
                                              : Colors.grey,
                                        ),
                                      ),
                                  ],
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  // bal felső értesítések: 1.5 mp-ig, nem fogják el a kattintást
  Widget _buildNotes(ColorScheme cs) {
    return IgnorePointer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final n in _notes)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                n.text,
                style: GoogleFonts.inter(fontSize: 13, color: cs.onSurface),
              ),
            ),
        ],
      ),
    );
  }

  // a vim-sáv: a munkaterület a saját alján jeleníti meg
  Widget buildStatusBar(ColorScheme cs) {
    final label = _mqInput ? "INPUT" : _mwFocus ? "VIEW" : switch (_mode) {
      _Mode.insert => "INSERT",
      _Mode.visual => "VISUAL",
      _Mode.normal => "NORMAL",
    };
    final style = GoogleFonts.inter(fontSize: 12, color: cs.onSurface);
    return Container(
      height: 24,
      color: cs.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Text(
            label,
            style: style.copyWith(
              fontWeight: FontWeight.w700,
              color: kAccent,
            ),
          ),
          if (_cmdMode) ...[
            const SizedBox(width: 12),
            Text(":$_cmdBuf", style: style),
          ] else if (_cmdError != null) ...[
            const SizedBox(width: 12),
            Text(_cmdError!, style: style.copyWith(color: cs.error)),
          ],
          const Spacer(),
          Text(_pending, style: style),
          const SizedBox(width: 12),
          Text(kPanelName, style: style),
        ],
      ),
    );
  }
}

// pöttyös függőleges vonal a számozás mellett, a többsoros (tördelt) sorokhoz
class _DotPainter extends CustomPainter {
  const _DotPainter(this.color, {required this.x});

  final Color color;
  final double x; // a pöttyök vízszintes helye a számozás-oszlopban

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (double y = 6; y < size.height; y += 10) {
      canvas.drawCircle(Offset(x, y), 1.2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DotPainter old) =>
      old.color != color || old.x != x;
}
