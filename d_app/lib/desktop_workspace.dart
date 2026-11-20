import "dart:convert";
import "dart:math";

import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "auth/auth_gate.dart";
import "auth/auth_screens.dart";
import "cloud/drive_client.dart";
import "vim_editor.dart";

// Asztali munkaterület: csoportok, lapok, ablakok (osztott nézet) és a globális vim-sáv.
// Mobilon nem fut (ott külön szerkesztő van).
//
// Fogalmak:
//   Lap: egy nézet (napló, beállítások). Számjelet kap (1–9), záráskor felszabadul.
//   Csoport: számozott (1–9) lapcsoport, saját lapokkal és ablak-elrendezéssel.
//   Ablak: a csoport egy része, egy lapot mutat. Egyelőre csak jobbra osztás van.
//
// Billentyűk:
//   Ctrl+Shift+P       választó: j/k vagy nyilak, Enter = új lap jobbra (osztott ablak),
//                      o = új lap az aktuális ablakban, Esc / Ctrl+Shift+P = bezár
//   Ctrl+W h/j/k/l     ablakok közötti mozgás a csoporton belül
//   Alt+1…9            csoportra ugrás
//   Alt+Shift+1…9      az aktuális lap átvitele abba a csoportba (ha nincs, létrejön)
//   Alt+c              az aktuális lap bezárása
// A Napló egyszerre csak egyszer lehet nyitva. A tabsávon kattintva a lap az aktuális ablakba kerül.

enum _Kind { journal, settings }

String _kindTitle(_Kind k) => k == _Kind.journal ? "Napló" : "Beállítások";

enum _Dir { left, down, up, right }

const double _chipW = 26; // egy tabsávi elem szélessége
const double _labelW = 140; // a középső (aktuális lap) felirat szélessége

class _Tab {
  _Tab(this.id, this.kind, this.mark);

  final int id;
  final _Kind kind;
  final int mark; // a tabsávon látszó szám (1–9), 0 ha nincs
}

// Ablak-elrendezés: levél = egy ablak (egy lapot mutat); elágazás = két rész.
abstract class _Node {}

class _Leaf extends _Node {
  _Leaf(this.tabId);

  int tabId;
}

class _Split extends _Node {
  _Split(this.horizontal, this.a, this.b);

  final bool horizontal; // true: egymás mellett, false: egymás alatt
  _Node a;
  _Node b;
}

// Normalizált téglalap (0..1), a szomszédsághoz és az osztás helyéhez
class _Rect {
  const _Rect(this.l, this.t, this.r, this.b);

  final double l;
  final double t;
  final double r;
  final double b;
}

class _Group {
  _Group(this.num);

  final int num;
  final List<int> tabs = []; // a csoport összes lapja, a látható és a rejtett is
  _Node? layout; // null, ha a csoportban nincs látható ablak
}

class _Chip {
  const _Chip({
    required this.label,
    this.group,
    this.tabId,
    this.active = false,
    this.dim = false,
  });

  final String label;
  final int? group;
  final int? tabId;
  final bool active;
  final bool dim; // rejtett lap
}

Map<int, _Rect> _rectsOf(_Node root) {
  final out = <int, _Rect>{};
  void walk(_Node n, _Rect r) {
    if (n is _Leaf) {
      out[n.tabId] = r;
    } else if (n is _Split) {
      if (n.horizontal) {
        final m = (r.l + r.r) / 2;
        walk(n.a, _Rect(r.l, r.t, m, r.b));
        walk(n.b, _Rect(m, r.t, r.r, r.b));
      } else {
        final m = (r.t + r.b) / 2;
        walk(n.a, _Rect(r.l, r.t, r.r, m));
        walk(n.b, _Rect(r.l, m, r.r, r.b));
      }
    }
  }

  walk(root, const _Rect(0, 0, 1, 1));
  return out;
}

bool _near(double a, double b) => (a - b).abs() < 1e-6;

// Levél eltávolítása; az elágazás másik fele veszi át a helyét
_Node? _without(_Node n, int id) {
  if (n is _Leaf) return n.tabId == id ? null : n;
  final s = n as _Split;
  final a = _without(s.a, id);
  final b = _without(s.b, id);
  if (a == null) return b;
  if (b == null) return a;
  s.a = a;
  s.b = b;
  return s;
}

// Levél helyére új elágazás kerül; a meglévő levél mellé az új
_Node _splitLeaf(
  _Node n,
  int target,
  _Node added, {
  required bool horizontal,
  required bool addedFirst,
}) {
  if (n is _Leaf) {
    if (n.tabId != target) return n;
    return addedFirst
        ? _Split(horizontal, added, n)
        : _Split(horizontal, n, added);
  }
  final s = n as _Split;
  s.a = _splitLeaf(s.a, target, added,
      horizontal: horizontal, addedFirst: addedFirst);
  s.b = _splitLeaf(s.b, target, added,
      horizontal: horizontal, addedFirst: addedFirst);
  return s;
}

// Levelek átnevezése egyszerre (a régi azonosítók alapján)
void _relabel(_Node n, Map<int, int> m) {
  if (n is _Leaf) {
    n.tabId = m[n.tabId] ?? n.tabId;
  } else if (n is _Split) {
    _relabel(n.a, m);
    _relabel(n.b, m);
  }
}

class DesktopWorkspace extends StatefulWidget {
  const DesktopWorkspace({
    super.key,
    required this.drive,
    required this.onReconnect,
  });

  final DriveClient drive;
  final Future<void> Function() onReconnect;

  @override
  State<DesktopWorkspace> createState() => _DesktopWorkspaceState();
}

class _DesktopWorkspaceState extends State<DesktopWorkspace> {
  final FocusNode _root = FocusNode(debugLabel: "workspace");
  final FocusNode _journalFocus = FocusNode(debugLabel: "journal");
  final FocusNode _palFocus = FocusNode(debugLabel: "palette");
  // a napló állapota megmarad, ha áthelyeződik vagy rejtett csoportban van
  final GlobalKey<VimEditorState> _journalKey = GlobalKey<VimEditorState>();

  final List<_Tab> _tabs = [];
  final Map<int, _Group> _groups = {};
  int _curGroup = 1;
  int _focused = -1; // a fókuszos ablakban lévő lap, -1 ha nincs
  int _lastFocused = -1;
  int _flash = 0; // fókuszváltáskor nő, a osztás-vonal ettől villan
  int _nextId = 0;
  bool _palette = false;
  int _palSel = 0;
  bool _winPending = false; // Ctrl+W után a következő hjkl ablakot mozgat
  int _setSel = 0; // a beállítások kijelölt tétele

  @override
  void initState() {
    super.initState();
    final journal = _addTab(_Kind.journal);
    final g = _group(1);
    g.tabs.add(journal.id);
    g.layout = _Leaf(journal.id);
    _focused = journal.id;
    _syncFocus();
  }

  @override
  void dispose() {
    _root.dispose();
    _journalFocus.dispose();
    _palFocus.dispose();
    super.dispose();
  }

  // ---- lapok és csoportok ----

  _Tab _addTab(_Kind kind) {
    final used = {for (final t in _tabs) t.mark};
    var mark = 0;
    for (var n = 1; n <= 9; n++) {
      if (!used.contains(n)) {
        mark = n;
        break;
      }
    }
    final tab = _Tab(_nextId++, kind, mark);
    _tabs.add(tab);
    return tab;
  }

  _Tab _tab(int id) => _tabs.firstWhere((t) => t.id == id);

  _Tab? _ofKind(_Kind kind) {
    for (final t in _tabs) {
      if (t.kind == kind) return t;
    }
    return null;
  }

  _Group _group(int n) => _groups.putIfAbsent(n, () => _Group(n));

  _Group get _grp => _groups[_curGroup]!;

  int? _groupOf(int tabId) {
    for (final g in _groups.values) {
      if (g.tabs.contains(tabId)) return g.num;
    }
    return null;
  }

  bool _visibleIn(_Group g, int id) =>
      g.layout != null && _rectsOf(g.layout!).containsKey(id);

  int _firstLeafOf(_Group g) =>
      g.layout == null ? -1 : _rectsOf(g.layout!).keys.first;

  // Ha a csoportból minden ablak eltűnt, de van rejtett lap, az egyik látszódjon
  void _ensureLayout(_Group g) {
    if (g.layout == null && g.tabs.isNotEmpty) g.layout = _Leaf(g.tabs.first);
  }

  // Lap elhelyezése a fókuszos ablakban (split: új ablak jobbra)
  void _placeInFocused(_Group g, int id, {required bool split}) {
    if (g.layout == null) {
      g.layout = _Leaf(id);
    } else if (split) {
      g.layout = _splitLeaf(g.layout!, _focused, _Leaf(id),
          horizontal: true, addedFirst: false);
    } else {
      _relabel(g.layout!, {_focused: id});
    }
  }

  // Ablakok közötti szomszéd a csoporton belül
  int? _neighbor(int from, _Dir d) {
    final layout = _grp.layout;
    if (layout == null) return null;
    final rects = _rectsOf(layout);
    final f = rects[from];
    if (f == null) return null;
    const eps = 1e-6;
    int? best;
    var bestDist = double.infinity;
    for (final e in rects.entries) {
      if (e.key == from) continue;
      final c = e.value;
      final overlapX = c.l < f.r - eps && c.r > f.l + eps;
      final overlapY = c.t < f.b - eps && c.b > f.t + eps;
      double? dist;
      if (d == _Dir.left && overlapY && c.r <= f.l + eps) dist = f.l - c.r;
      if (d == _Dir.right && overlapY && c.l >= f.r - eps) dist = c.l - f.r;
      if (d == _Dir.up && overlapX && c.b <= f.t + eps) dist = f.t - c.b;
      if (d == _Dir.down && overlapX && c.t >= f.b - eps) dist = c.t - f.b;
      if (dist != null && dist < bestDist) {
        bestDist = dist;
        best = e.key;
      }
    }
    return best;
  }

  // ---- fókusz ----

  // A billentyűfókuszt a fókuszos lap követi (szerkesztő vagy munkaterület).
  // Fókuszváltáskor a osztás-vonal egy pillanatra kiemelődik.
  void _syncFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _palette) return;
      if (_focused != _lastFocused) {
        _lastFocused = _focused;
        setState(() => _flash++);
      }
      if (_focused >= 0 && _tab(_focused).kind == _Kind.journal) {
        _journalFocus.requestFocus();
      } else {
        _root.requestFocus();
      }
    });
  }

  void _setFocus(int id) {
    setState(() => _focused = id);
    _syncFocus();
  }

  void _focusDir(_Dir d) {
    final n = _neighbor(_focused, d);
    if (n != null) _setFocus(n);
  }

  // ---- műveletek ----

  void _openTab(_Kind kind, {required bool split}) {
    if (kind == _Kind.journal) {
      final existing = _ofKind(kind);
      if (existing != null) {
        _showTab(existing.id);
        return;
      }
    }
    setState(() {
      final tab = _addTab(kind);
      final g = _grp;
      g.tabs.add(tab.id);
      _placeInFocused(g, tab.id, split: split);
      _focused = tab.id;
    });
    _syncFocus();
  }

  // Lap megjelenítése az aktuális ablakban (tabsávos kattintás, megnyitott napló)
  void _showTab(int id) {
    final gn = _groupOf(id);
    if (gn == null) return;
    setState(() {
      if (gn != _curGroup) {
        _curGroup = gn;
        _focused = _firstLeafOf(_grp);
      }
      final g = _grp;
      if (!_visibleIn(g, id)) _placeInFocused(g, id, split: false);
      _focused = id;
    });
    _syncFocus();
  }

  void _gotoGroup(int n) {
    if (n == _curGroup) return;
    setState(() {
      _group(n);
      _curGroup = n;
      _focused = _firstLeafOf(_grp);
    });
    _syncFocus();
  }

  // Az aktuális lap átvitele másik csoportba, és oda követjük
  void _moveTabToGroup(int n) {
    if (_focused < 0 || n == _curGroup) return;
    final id = _focused;
    setState(() {
      final from = _grp;
      from.tabs.remove(id);
      if (from.layout != null) from.layout = _without(from.layout!, id);
      _ensureLayout(from);
      final to = _group(n);
      to.tabs.add(id);
      if (to.layout == null) {
        to.layout = _Leaf(id);
      } else {
        to.layout = _splitLeaf(to.layout!, _firstLeafOf(to), _Leaf(id),
            horizontal: true, addedFirst: false);
      }
      _curGroup = n;
      _focused = id;
    });
    _syncFocus();
  }

  void _closeFocused() {
    if (_focused < 0) return;
    final id = _focused;
    final g = _grp;
    final next = _neighbor(id, _Dir.left) ??
        _neighbor(id, _Dir.up) ??
        _neighbor(id, _Dir.right) ??
        _neighbor(id, _Dir.down);
    setState(() {
      g.tabs.remove(id);
      _tabs.removeWhere((t) => t.id == id);
      g.layout = _without(g.layout!, id);
      _ensureLayout(g);
      _focused = next ?? _firstLeafOf(g);
    });
    _syncFocus();
  }

  void _togglePalette() {
    setState(() {
      _palette = !_palette;
      _palSel = 0;
    });
    if (_palette) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _palette) _palFocus.requestFocus();
      });
    } else {
      _syncFocus();
    }
  }

  void _pick({required bool split}) {
    final kind = _Kind.values[_palSel];
    setState(() => _palette = false);
    _openTab(kind, split: split);
  }

  // A beállítások tételei: 0 = fiók újrakötése, 1 = PIN változtatása
  void _settingsAction() {
    if (_setSel == 0) {
      widget.onReconnect();
    } else {
      _changePin();
    }
  }

  void _changePin() {
    final drive = widget.drive;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(
          builder: (ctx) => PinSetupScreen(
            onSaved: (pin) async {
              await drive.write(kPinPath, jsonEncode({"pin": pin}));
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
          ),
        ))
        .then((_) {
      if (mounted) _syncFocus();
    });
  }

  void _onJournalChanged() {
    if (mounted) setState(() {});
  }

  // ---- billentyűk ----

  // A munkaterület billentyűi. A szerkesztő a Ctrl- és Alt-kombinációkat
  // továbbengedi (ignored), így ezek itt érkeznek meg.
  KeyEventResult _onRootKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final hk = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (hk.isControlPressed && hk.isShiftPressed &&
        key == LogicalKeyboardKey.keyP) {
      _togglePalette();
      return KeyEventResult.handled;
    }
    if (_winPending) {
      _winPending = false;
      final d = _dirOf(key);
      if (d != null) _focusDir(d);
      return KeyEventResult.handled;
    }
    if (hk.isControlPressed && !hk.isShiftPressed && !hk.isAltPressed &&
        key == LogicalKeyboardKey.keyW) {
      _winPending = true;
      return KeyEventResult.handled;
    }
    if (hk.isAltPressed) {
      return _altKey(key, hk.isShiftPressed)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (_focused >= 0 && _tab(_focused).kind == _Kind.settings) {
      return _settingsKey(key);
    }
    return KeyEventResult.ignored;
  }

  _Dir? _dirOf(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.keyH) return _Dir.left;
    if (key == LogicalKeyboardKey.keyJ) return _Dir.down;
    if (key == LogicalKeyboardKey.keyK) return _Dir.up;
    if (key == LogicalKeyboardKey.keyL) return _Dir.right;
    return null;
  }

  bool _altKey(LogicalKeyboardKey key, bool shift) {
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    for (var i = 0; i < digits.length; i++) {
      if (key == digits[i]) {
        if (shift) {
          _moveTabToGroup(i + 1);
        } else {
          _gotoGroup(i + 1);
        }
        return true;
      }
    }
    if (key == LogicalKeyboardKey.keyC) {
      _closeFocused();
      return true;
    }
    return false;
  }

  KeyEventResult _settingsKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.keyJ ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.keyK ||
        key == LogicalKeyboardKey.arrowUp) {
      setState(() => _setSel = (_setSel + 1) % 2);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _settingsAction();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onPaletteKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.handled;
    final hk = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final n = _Kind.values.length;
    if (key == LogicalKeyboardKey.escape ||
        (hk.isControlPressed &&
            hk.isShiftPressed &&
            key == LogicalKeyboardKey.keyP)) {
      _togglePalette();
    } else if (key == LogicalKeyboardKey.keyJ ||
        key == LogicalKeyboardKey.arrowDown) {
      setState(() => _palSel = (_palSel + 1) % n);
    } else if (key == LogicalKeyboardKey.keyK ||
        key == LogicalKeyboardKey.arrowUp) {
      setState(() => _palSel = (_palSel - 1 + n) % n);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _pick(split: true);
    } else if (key == LogicalKeyboardKey.keyO) {
      _pick(split: false);
    }
    return KeyEventResult.handled;
  }

  // ---- megjelenítés ----

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bar = _journalKey.currentState?.buildStatusBar(cs);
    final groups = _groups.values.toList()
      ..sort((a, b) => a.num.compareTo(b.num));
    return Focus(
      focusNode: _root,
      onKeyEvent: _onRootKey,
      child: Column(
        children: [
          _buildTabBar(groups, cs),
          Expanded(
            child: Stack(
              children: [
                // minden csoport él; a nem aktívak rejtve, így a napló állapota megmarad
                for (final g in groups)
                  Positioned.fill(
                    key: ValueKey("group${g.num}"),
                    child: Offstage(
                      offstage: g.num != _curGroup,
                      child: _buildGroup(g, cs),
                    ),
                  ),
                if (_palette) ..._buildPalette(cs),
              ],
            ),
          ),
          if (bar != null) bar,
        ],
      ),
    );
  }

  Widget _buildGroup(_Group g, ColorScheme cs) {
    if (g.layout == null) {
      return Center(
        child: Text(
          "Üres csoport · Ctrl+Shift+P: új lap",
          style: TextStyle(color: cs.outline),
        ),
      );
    }
    final rects = _rectsOf(g.layout!);
    final fr = g.num == _curGroup ? rects[_focused] : null;
    return _buildNode(g.layout!, cs, const _Rect(0, 0, 1, 1), fr);
  }

  Widget _buildNode(_Node n, ColorScheme cs, _Rect r, _Rect? fr) {
    if (n is _Leaf) return _buildWindow(_tab(n.tabId), cs);
    final s = n as _Split;
    final bool adj;
    final _Rect ra;
    final _Rect rb;
    if (s.horizontal) {
      final m = (r.l + r.r) / 2;
      ra = _Rect(r.l, r.t, m, r.b);
      rb = _Rect(m, r.t, r.r, r.b);
      adj = fr != null &&
          (_near(fr.r, m) || _near(fr.l, m)) &&
          fr.t < r.b - 1e-6 &&
          fr.b > r.t + 1e-6;
    } else {
      final m = (r.t + r.b) / 2;
      ra = _Rect(r.l, r.t, r.r, m);
      rb = _Rect(r.l, m, r.r, r.b);
      adj = fr != null &&
          (_near(fr.b, m) || _near(fr.t, m)) &&
          fr.l < r.r - 1e-6 &&
          fr.r > r.l + 1e-6;
    }
    final divider = _Divider(
      horizontal: s.horizontal,
      active: adj,
      flash: _flash,
      base: cs.outlineVariant,
      accent: cs.primary,
    );
    final kids = [
      Expanded(child: _buildNode(s.a, cs, ra, fr)),
      divider,
      Expanded(child: _buildNode(s.b, cs, rb, fr)),
    ];
    return s.horizontal
        ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: kids)
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kids);
  }

  Widget _buildWindow(_Tab tab, ColorScheme cs) {
    final body = switch (tab.kind) {
      _Kind.journal => VimEditor(
          key: _journalKey,
          drive: widget.drive,
          focus: _journalFocus,
          onChanged: _onJournalChanged,
          passKeys: () => _winPending,
        ),
      _Kind.settings => _SettingsPage(
          active: tab.id == _focused,
          sel: _setSel,
          onTap: (i) {
            setState(() => _setSel = i);
            _settingsAction();
          },
        ),
    };
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (tab.id != _focused) _setFocus(tab.id);
      },
      child: body,
    );
  }

  // Tabsáv: csoportszámok és lapjelek; középen az aktuális lap neve.
  // Ha a bal oldali elemek elérnék a középső feliratot, a többi a felirat után folytatódik.
  Widget _buildTabBar(List<_Group> groups, ColorScheme cs) {
    final chips = <_Chip>[];
    for (final g in groups) {
      chips.add(_Chip(
        label: "${g.num}",
        group: g.num,
        active: g.num == _curGroup,
      ));
      for (final id in g.tabs) {
        final t = _tab(id);
        chips.add(_Chip(
          label: t.mark == 0 ? "·" : "${t.mark}",
          tabId: id,
          active: id == _focused,
          dim: !_visibleIn(g, id),
        ));
      }
      chips.add(const _Chip(label: "|"));
    }
    final cur = _focused >= 0 ? _tab(_focused) : null;
    final title = cur == null ? "Üres" : _kindTitle(cur.kind);

    return Container(
      height: 26,
      color: cs.surfaceContainerHighest,
      child: LayoutBuilder(
        builder: (context, box) {
          final half = max(0.0, (box.maxWidth - _labelW) / 2);
          final k = (half / _chipW).floor().clamp(0, chips.length);
          return Row(
            children: [
              SizedBox(
                width: half,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [for (final c in chips.take(k)) _chipView(c, cs)],
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: _labelW,
                child: Center(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: cs.onSurface),
                  ),
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [for (final c in chips.skip(k)) _chipView(c, cs)],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chipView(_Chip c, ColorScheme cs) {
    final child = SizedBox(
      width: _chipW,
      child: Center(
        child: Text(
          c.label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: c.active ? FontWeight.w700 : FontWeight.w400,
            color: c.active
                ? cs.primary
                : (c.dim ? cs.outline : cs.onSurface),
          ),
        ),
      ),
    );
    if (c.group != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _gotoGroup(c.group!),
        child: child,
      );
    }
    if (c.tabId != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showTab(c.tabId!),
        child: child,
      );
    }
    return child;
  }

  List<Widget> _buildPalette(ColorScheme cs) {
    final rows = <Widget>[];
    for (var i = 0; i < _Kind.values.length; i++) {
      final kind = _Kind.values[i];
      final sel = i == _palSel;
      final open = kind == _Kind.journal && _ofKind(kind) != null;
      rows.add(Container(
        color: sel ? cs.primaryContainer : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _kindTitle(kind),
                style: TextStyle(
                  color: sel ? cs.onPrimaryContainer : cs.onSurface,
                  fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (open)
              Text("nyitva", style: TextStyle(fontSize: 12, color: cs.outline)),
          ],
        ),
      ));
    }
    return [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _togglePalette,
          child: const ColoredBox(color: Color(0x88000000)),
        ),
      ),
      Positioned(
        top: 64,
        left: 0,
        right: 0,
        child: Center(
          child: SizedBox(
            width: 420,
            child: Focus(
              focusNode: _palFocus,
              onKeyEvent: _onPaletteKey,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...rows,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                      child: Text(
                        "Enter: új lap jobbra · o: új lap itt · Esc: bezár",
                        style: TextStyle(fontSize: 11, color: cs.outline),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

// Ablakok közötti osztás: egy vékony vonal. Fókuszváltáskor a fókuszhoz tartozó
// vonal egy pillanatra kiemelődik, majd elhalványul.
class _Divider extends StatelessWidget {
  const _Divider({
    required this.horizontal,
    required this.active,
    required this.flash,
    required this.base,
    required this.accent,
  });

  final bool horizontal; // true: függőleges vonal (egymás mellett)
  final bool active;
  final int flash;
  final Color base;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    Widget line = ColoredBox(color: base);
    if (active) {
      line = Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: base),
          TweenAnimationBuilder<double>(
            key: ValueKey(flash),
            tween: Tween<double>(begin: 1, end: 0),
            duration: const Duration(milliseconds: 700),
            builder: (context, v, _) =>
                ColoredBox(color: Color.lerp(base, accent, v)!),
          ),
        ],
      );
    }
    return horizontal
        ? SizedBox(width: 2, child: line)
        : SizedBox(height: 2, child: line);
  }
}

// Beállítások: szekciók, tételek. j/k vagy nyilak mozognak, Enter választ.
class _SettingsPage extends StatelessWidget {
  const _SettingsPage({
    required this.active,
    required this.sel,
    required this.onTap,
  });

  final bool active;
  final int sel;
  final void Function(int index) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    Widget item(int index, String label) {
      final selected = active && sel == index;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(index),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          color: selected ? cs.primaryContainer : null,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? cs.onPrimaryContainer : cs.onSurface,
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 420,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("Beállítások", style: theme.textTheme.titleLarge),
              const SizedBox(height: 20),
              Text("Fiók", style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              item(0, "Fiók újrakötése"),
              item(1, "PIN változtatása"),
              const SizedBox(height: 12),
              Text(
                "j/k: mozgás · Enter: választ",
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
