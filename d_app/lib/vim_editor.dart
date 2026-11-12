import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:google_fonts/google_fonts.dart";

import "line_render.dart";

enum _Mode { normal, insert, visual }

class VimEditor extends StatefulWidget {
  const VimEditor({super.key});

  @override
  State<VimEditor> createState() => _VimEditorState();
}

class _VimEditorState extends State<VimEditor> {
  static const double _fontSize = 16;
  static const double _lineHeight = 1.5;
  static const double _gutterWidth = 48;

  final FocusNode _focus = FocusNode();
  final GlobalKey _cursorKey = GlobalKey(); // az aktuális sor, görgetéshez

  List<String> _lines = [""];
  int _row = 0;
  int _col = 0;
  _Mode _mode = _Mode.normal;
  String _pending = "";
  String _count = ""; // darabszám a parancs előtt (pl. 10h)
  int _pendingN = 1; // a függőben lévő parancs (d/y) darabszáma
  int? _anchor; // vizuális módban a kijelölés kezdősora
  List<String> _register = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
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

  // ---- szerkesztés ----

  void _insertText(String t) {
    final s = _lines[_row];
    _lines[_row] = s.substring(0, _col) + t + s.substring(_col);
    _col += t.length;
  }

  void _newline() {
    final s = _lines[_row];
    _lines[_row] = s.substring(0, _col);
    _lines.insert(_row + 1, s.substring(_col));
    _row++;
    _col = 0;
  }

  void _backspace() {
    if (_col > 0) {
      final s = _lines[_row];
      _lines[_row] = s.substring(0, _col - 1) + s.substring(_col);
      _col--;
    } else if (_row > 0) {
      final prev = _lines[_row - 1];
      _lines[_row - 1] = prev + _lines[_row];
      _lines.removeAt(_row);
      _row--;
      _col = prev.length;
    }
  }

  void _deleteChar() {
    final s = _lines[_row];
    if (s.isEmpty) return;
    _lines[_row] = s.substring(0, _col) + s.substring(_col + 1);
  }

  void _deleteLines(int from, int to) {
    _register = _lines.sublist(from, to + 1);
    _lines.removeRange(from, to + 1);
    if (_lines.isEmpty) _lines.add("");
    _row = from;
    _col = 0;
  }

  void _yankLines(int from, int to) {
    _register = _lines.sublist(from, to + 1);
  }

  void _paste(int at) {
    if (_register.isEmpty) return;
    _lines.insertAll(at, _register);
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
    setState(() {
      switch (_mode) {
        case _Mode.insert:
          _handleInsert(event);
        case _Mode.visual:
          _handleVisual(event);
        case _Mode.normal:
          _handleNormal(event);
      }
      _clamp();
    });
    _ensureVisible();
    return KeyEventResult.handled;
  }

  void _handleInsert(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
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
      _row--;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _row++;
    } else {
      final ch = event.character;
      if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 0x20) {
        _insertText(ch);
      }
    }
  }

  void _handleNormal(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _col--;
      return;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _col++;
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
      if (p == "m" && ch == "s") _wrap("<section>", "");
      if (p == "m" && ch == "c") _insertCodeBlock();
      if (p == "c" && ch == "w") _wrap("</c>", "");
      if (p == "c" && colorKeys.containsKey(ch)) {
        _wrap("<c:${colorKeys[ch]}>", "");
      }
      return;
    }

    switch (ch) {
      case "h":
        _col -= n;
        break;
      case "l":
        _col += n;
        break;
      case "j":
        _row += n;
        break;
      case "k":
        _row -= n;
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
        _pending = "m"; // ms: szakasz, mc: kódblokk
        break;
      case "c":
        _pending = "c"; // cw: alapszín, c + színbillentyű: szín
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
        _lines.insert(_row + 1, "");
        _row++;
        _col = 0;
        _enterInsert();
        break;
      case "O":
        _lines.insert(_row, "");
        _col = 0;
        _enterInsert();
        break;
    }
  }

  // ---- beszúrás segédek (ms: szakasz, mc: kódblokk) ----

  void _wrap(String before, String after) {
    final s = _lines[_row];
    _lines[_row] = s.substring(0, _col) + before + after + s.substring(_col);
    _col += before.length;
    _mode = _Mode.insert;
  }

  void _insertCodeBlock() {
    _lines.insertAll(_row + 1, ["```", "", "```"]);
    _row += 2;
    _col = 0;
    _mode = _Mode.insert;
  }

  // melyik sor van kódblokkban (a ``` sorok is, ezek jelzik a határt)
  List<bool> _codeFlags() {
    final flags = List<bool>.filled(_lines.length, false);
    var open = false;
    for (var i = 0; i < _lines.length; i++) {
      if (_lines[i].trimLeft().startsWith("```")) {
        flags[i] = true;
        open = !open;
      } else {
        flags[i] = open;
      }
    }
    return flags;
  }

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

    switch (ch) {
      case "j":
        _row++;
        break;
      case "k":
        _row--;
        break;
      case "y":
        _yankLines(_selFrom, _selTo);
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

  void _ensureVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _cursorKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: Duration.zero);
    });
  }

  // ---- megjelenítés ----

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final code = _codeFlags();
    final infos = analyzeLines(_lines);
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _focus.requestFocus(),
        child: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  for (var i = 0; i < _lines.length; i++)
                    _buildRow(i, cs, code[i], infos[i]),
                ],
              ),
            ),
            _buildStatusBar(cs),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(int i, ColorScheme cs, bool inCode, LineInfo info) {
    final isCur = i == _row;
    final base = GoogleFonts.inter(
      fontSize: _fontSize,
      height: _lineHeight,
      color: cs.onSurface,
    );
    final mono = GoogleFonts.jetBrainsMono(
      fontSize: _fontSize,
      height: _lineHeight,
      color: cs.onSurface,
    );
    final num = isCur ? i + 1 : (i - _row).abs();
    final gutterStyle = GoogleFonts.inter(
      fontSize: _fontSize,
      height: _lineHeight,
      color: isCur ? cs.onSurface : cs.onSurfaceVariant,
      fontWeight: isCur ? FontWeight.w700 : FontWeight.w400,
    );

    final selected = _mode == _Mode.visual && i >= _selFrom && i <= _selTo;
    final row = Row(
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
          child: Container(
            color: inCode ? cs.surfaceContainerHighest : null,
            padding: inCode ? const EdgeInsets.symmetric(horizontal: 8) : null,
            child: isCur
                ? _buildCursorLine(inCode ? mono : base, info)
                : Text.rich(
                    buildLine(
                      line: _lines[i],
                      info: info,
                      base: inCode ? mono : base,
                      hideTags: true,
                    ),
                  ),
          ),
        ),
      ],
    );
    return Container(
      key: isCur ? _cursorKey : null,
      color: selected ? cs.primaryContainer : null,
      child: row,
    );
  }

  Widget _buildCursorLine(TextStyle base, LineInfo info) {
    final s = _lines[_row];
    final col = _col.clamp(0, s.length);
    final normal = _mode != _Mode.insert;

    // normál módban a teljes karakter zöld blokk, beszúrásban vékony vonal
    final Widget cursor;
    if (normal) {
      final ch = col < s.length ? s[col] : " ";
      final a = col < s.length
          ? info.attrs[col]
          : const CharAttr(null, false, false);
      cursor = Container(
        color: Colors.green,
        child: Text(
          ch,
          style: attrStyle(base, a).copyWith(color: Colors.black),
        ),
      );
    } else {
      cursor = Container(
        width: 2,
        height: (base.fontSize ?? _fontSize) * (base.height ?? _lineHeight),
        color: Colors.green,
      );
    }

    return Text.rich(
      buildLine(
        line: s,
        info: info,
        base: base,
        hideTags: false,
        cursorAt: col,
        cursorIsBlock: normal,
        cursorWidget: cursor,
      ),
    );
  }

  Widget _buildStatusBar(ColorScheme cs) {
    final label = switch (_mode) {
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
              color: Colors.green,
            ),
          ),
          const Spacer(),
          Text(_pending, style: style),
        ],
      ),
    );
  }
}
