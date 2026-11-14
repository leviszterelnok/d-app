import "package:flutter/material.dart";

import "config.dart";

// Mobil nézet: egy szövegmező a billentyűzet fölötti eszköztárral.
// A kódblokkok kerettel, sorszámozással és nyelvcímkével rajzolódnak
// (CustomPaint), a szöveg a mező alatt ugyanazzal a TextPainter-rel készül.

const double _toolbarHeight = 48;
const double _lineH = 24; // fontSize 16 * height 1.5
const double _textTop = 8;
const double _textLeft = 52; // a kódkeret és a sorszám fér ide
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

bool _isFence(String line) => line.trimLeft().startsWith("```");

// vázlat (QTask): név és alap szöveg
class _MqItem {
  const _MqItem(this.name, this.base);

  final String name;
  final String base;
}

// egy állapot-pillanatkép: szöveg, szekció-jelölők soronként, kurzor
class _Snap {
  const _Snap(this.text, this.sec, this.offset);

  final String text;
  final List<bool> sec;
  final int offset;
}

// bal felső (most: felső középső) értesítés, 1.5 mp-ig látszik
class _Note {
  const _Note(this.id, this.text);

  final int id;
  final String text;
}

// A szekció-jelölők a szövegen kívül vannak, ezért a stílust a vezérlő
// rajzolja ki. A szöveg nem változik, így a kurzor pozíciója stabil marad.
class _StyledController extends TextEditingController {
  List<bool> sec = [false];
  Color secColor = Colors.white;
  Color codeColor = Colors.white;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final lines = text.split("\n");
    final children = <TextSpan>[];
    var inCode = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fence = _isFence(line);
      final isCode = fence || inCode;
      if (fence) inCode = !inCode;
      var st = style ?? _editorStyle;
      if (i < sec.length && sec[i]) {
        st = st.copyWith(
            fontWeight: FontWeight.w700, fontSize: 20, color: secColor);
      }
      // KÓDBLOKK: IDEIGLENESEN KIKAPCSOLVA
      // if (isCode) {
      //   st = st.copyWith(fontFamily: "monospace", color: codeColor);
      // }
      final t = i < lines.length - 1 ? "$line\n" : line;
      children.add(TextSpan(text: t, style: st));
    }
    return TextSpan(style: style ?? _editorStyle, children: children);
  }
}

// Kódkeret, sorszám (a bal szélen) és a nyelv (a nyitó ``` sor) rajza.
class _FramePainter extends CustomPainter {
  _FramePainter({
    required this.tp,
    required this.lines,
    required this.fill,
    required this.border,
    required this.numColor,
  });

  final TextPainter tp;
  final List<String> lines;
  final Color fill;
  final Color border;
  final Color numColor;

  double _y(int row) =>
      tp.getOffsetForCaret(
        TextPosition(offset: _lineStart(lines, row)),
        Rect.zero,
      ).dy +
      _textTop;

  @override
  void paint(Canvas canvas, Size size) {
    final n = lines.length;
    var i = 0;
    while (i < n) {
      if (!_isFence(lines[i])) {
        i++;
        continue;
      }
      // blokk: nyitó ``` ... záró ``` (ha nincs záró, a szöveg végéig tart)
      final start = i;
      var close = i + 1;
      while (close < n && !_isFence(lines[close])) {
        close++;
      }
      final last = close < n ? close : n - 1;
      final top = _y(start);
      final bottom = _y(last) + _lineH;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTRB(40, top + 2, size.width - 12, bottom - 2),
        const Radius.circular(10),
      );
      canvas.drawRRect(rect, Paint()..color = fill);
      canvas.drawRRect(
        rect,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      // sorszámok: a nyitó sor után, a záró ``` előtt
      for (var r = start + 1; r < close && r < n; r++) {
        final num = TextPainter(
          text: TextSpan(
            text: "${r - start}",
            style: TextStyle(
              fontFamily: "monospace",
              fontSize: 12,
              color: numColor,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        num.paint(
          canvas,
          Offset(34 - num.width, _y(r) + (_lineH - num.height) / 2),
        );
      }
      i = last + 1;
    }
  }

  @override
  bool shouldRepaint(covariant _FramePainter old) => true;
}

class MobileEditor extends StatefulWidget {
  const MobileEditor({super.key});

  @override
  State<MobileEditor> createState() => _MobileEditorState();
}

class _MobileEditorState extends State<MobileEditor> {
  late final _StyledController _ctrl;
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
    _cur = const _Snap("", [false], 0);
    _addFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _editorFocus.dispose();
    _addFocus.dispose();
    _addCtrl.dispose();
    _scroll.dispose();
    super.dispose();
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

  // ---- állapot ----

  void _onTyped(String text) {
    final now = DateTime.now();
    final sec = _reconcile(_cur.text.split("\n"), _cur.sec, text.split("\n"));
    // 1 mp szünetnél új visszavonási lépés
    if (now.difference(_lastEdit) > const Duration(seconds: 1)) {
      _undo.add(_cur);
      _redo.clear();
    }
    _lastEdit = now;
    _cur = _Snap(text, sec, _offset);
    _ctrl.sec = sec;
    setState(() {});
    _afterChange();
  }

  // programozott változtatás: visszavonható lépés
  void _apply(List<String> lines, List<bool> sec, int offset) {
    _undo.add(_cur);
    _redo.clear();
    _lastEdit = DateTime.fromMillisecondsSinceEpoch(0);
    final text = lines.join("\n");
    final o = _clampInt(offset, 0, text.length);
    _cur = _Snap(text, sec, o);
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

  // ---- kódblokk ----

  // KÓDBLOKK: IDEIGLENESEN KIKAPCSOLVA
  /*
  void _codeBlock() {
    final lines = List.of(_cur.text.split("\n"));
    final sec = List.of(_cur.sec);
    final row = _rowOf(_offset);
    lines.insertAll(row + 1, ["```", "", "```"]);
    sec.insertAll(row + 1, [false, false, false]);
    _apply(lines, sec, _lineStart(lines, row + 2));
  }
  */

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
    _addFocus.requestFocus();
  }

  void _deleteQTask(_MqItem item) {
    setState(() {
      _mq.remove(item);
      _actionItem = null;
    });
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
    _ctrl.codeColor = cs.onSurface;
    final top = MediaQuery.paddingOf(context).top;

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
        final h = _textTop + tp.height + 40;
        return SizedBox(
          width: w,
          height: h,
          child: Stack(
            children: [
              // KÓDBLOKK: IDEIGLENESEN KIKAPCSOLVA
              // CustomPaint(
              //   size: Size(w, h),
              //   painter: _FramePainter(
              //     tp: tp,
              //     lines: _cur.text.split("\n"),
              //     fill: cs.surfaceContainerHighest,
              //     border: cs.outlineVariant,
              //     numColor: cs.onSurfaceVariant,
              //   ),
              // ),
              Positioned.fill(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _editorFocus,
                  autofocus: true,
                  maxLines: null,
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
    return Material(
      color: cs.surfaceContainerHigh,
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
              // KÓDBLOKK: IDEIGLENESEN KIKAPCSOLVA
              // _toolButton(Icons.code, "Kódblokk", _codeBlock),
            ],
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
                    if (item.base.isNotEmpty) ...[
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
                if (selected)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ExcludeFocus(
                        child: TextButton(
                          onPressed: () => _insertQTask(item),
                          child: const Text("Beillesztés"),
                        ),
                      ),
                      ExcludeFocus(
                        child: TextButton(
                          onPressed: () => _editQTask(item),
                          child: const Text("Szerkesztés"),
                        ),
                      ),
                      ExcludeFocus(
                        child: TextButton(
                          onPressed: () => _deleteQTask(item),
                          child: const Text("Törlés"),
                        ),
                      ),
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
