import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "cloud/drive_client.dart";
import "vim_editor.dart";

// Asztali munkaterület: lapok és osztott nézet. Mobilon nem fut (ott külön szerkesztő van).
//
// Billentyűk:
//   Ctrl+Shift+P       választó (wofi-szerű): j/k vagy nyilak mozognak,
//                      Enter = jobbra nyit (split), o = az aktuális helyen nyit,
//                      Esc vagy Ctrl+Shift+P = bezár (a szerkesztő kurzora megmarad)
//   Alt+h/j/k/l        fókusz a szomszédos lapra
//   Alt+Shift+h/j/k/l  a lap mozgatása (szomszéddal cserél; szélen új oszlopot/sort nyit)
//   Alt+1…9            fókusz a számozott lapra
//   Alt+c              az aktuális lap bezárása
// A Napló egyszerre csak egyszer lehet nyitva. Fókuszban lévő Beállításoknál Enter: fiók újrakötése.

enum _Kind { journal, settings }

String _kindTitle(_Kind k) => k == _Kind.journal ? "Napló" : "Beállítások";

enum _Dir { left, down, up, right }

class _Tab {
  _Tab(this.id, this.kind, this.num);

  final int id;
  final _Kind kind;
  final int? num; // 1–9, nyitáskor kap számot, záráskor felszabadul
}

// Osztott nézet: levél = egy lap; elágazás = két rész egymás mellett (horizontal)
// vagy egymás alatt.
abstract class _Node {}

class _Leaf extends _Node {
  _Leaf(this.tabId);

  int tabId;
}

class _Split extends _Node {
  _Split(this.horizontal, this.a, this.b);

  final bool horizontal;
  _Node a;
  _Node b;
}

// Normalizált téglalap (0..1), a szomszédság kereséséhez
class _Rect {
  const _Rect(this.l, this.t, this.r, this.b);

  final double l;
  final double t;
  final double r;
  final double b;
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
  // a napló állapota megmarad, ha a fa szerkezete változik (áthelyeződik)
  final GlobalKey _journalKey = GlobalKey();

  final List<_Tab> _tabs = []; // a nyitott lapok
  late _Node _layout;
  late int _focused; // a fókuszos lap azonosítója
  int _nextId = 0;
  bool _palette = false;
  int _palSel = 0;

  @override
  void initState() {
    super.initState();
    final journal = _addTab(_Kind.journal);
    _layout = _Leaf(journal.id);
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

  // ---- lapok ----

  _Tab _addTab(_Kind kind) {
    final used = {for (final t in _tabs) if (t.num != null) t.num!};
    int? num;
    for (var n = 1; n <= 9; n++) {
      if (!used.contains(n)) {
        num = n;
        break;
      }
    }
    final tab = _Tab(_nextId++, kind, num);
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

  // ---- fa-műveletek ----

  // Téglalapok a fában: a szomszédság kereséséhez
  Map<int, _Rect> _rects() {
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

    walk(_layout, const _Rect(0, 0, 1, 1));
    return out;
  }

  // A legközelebbi lap a megadott irányban (átfedő sávban)
  int? _neighbor(int from, _Dir d) {
    final rects = _rects();
    final f = rects[from]!;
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

  // Levél cseréje egy új elágazásra (a levél a helyén marad, mellé kerül az új)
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

  // Levelek átnevezése (egyszerre, a régi azonosítók alapján)
  void _relabel(_Node n, Map<int, int> m) {
    if (n is _Leaf) {
      n.tabId = m[n.tabId] ?? n.tabId;
    } else if (n is _Split) {
      _relabel(n.a, m);
      _relabel(n.b, m);
    }
  }

  // ---- műveletek ----

  // A billentyűfókuszt a fókuszos lap követi (szerkesztő vagy munkaterület)
  void _syncFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _palette) return;
      if (_tab(_focused).kind == _Kind.journal) {
        _journalFocus.requestFocus();
      } else {
        _root.requestFocus();
      }
    });
  }

  void _setFocused(int id) {
    setState(() => _focused = id);
    _syncFocus();
  }

  void _focusDir(_Dir d) {
    final n = _neighbor(_focused, d);
    if (n != null) _setFocused(n);
  }

  void _focusNum(int n) {
    for (final t in _tabs) {
      if (t.num == n) {
        _setFocused(t.id);
        return;
      }
    }
  }

  // Új lap nyitása: split = jobbra, különben az aktuális helyen (a régi lap zárul)
  void _open(_Kind kind, {required bool split}) {
    if (kind == _Kind.journal) {
      final existing = _ofKind(kind);
      if (existing != null) {
        _setFocused(existing.id);
        return;
      }
    }
    setState(() {
      final tab = _addTab(kind);
      if (split) {
        _layout = _splitLeaf(
          _layout,
          _focused,
          _Leaf(tab.id),
          horizontal: true,
          addedFirst: false,
        );
      } else {
        final old = _focused;
        _relabel(_layout, {old: tab.id});
        _tabs.remove(_tab(old));
      }
      _focused = tab.id;
    });
    _syncFocus();
  }

  void _closeFocused() {
    if (_tabs.length <= 1) return;
    final id = _focused;
    final next = _neighbor(id, _Dir.left) ??
        _neighbor(id, _Dir.up) ??
        _neighbor(id, _Dir.right) ??
        _neighbor(id, _Dir.down);
    setState(() {
      _layout = _without(_layout, id)!;
      _tabs.remove(_tab(id));
      _focused = next ?? _rects().keys.first;
    });
    _syncFocus();
  }

  // Lap mozgatása: szomszéddal cserél; szélen új oszlop/sor a szélen
  void _moveFocused(_Dir d) {
    final id = _focused;
    final other = _neighbor(id, d);
    if (other != null) {
      setState(() => _relabel(_layout, {id: other, other: id}));
      _syncFocus();
      return;
    }
    if (_tabs.length <= 1) return;
    setState(() {
      final rest = _without(_layout, id)!;
      final leaf = _Leaf(id);
      final horizontal = d == _Dir.left || d == _Dir.right;
      final first = d == _Dir.left || d == _Dir.up;
      _layout = first
          ? _Split(horizontal, leaf, rest)
          : _Split(horizontal, rest, leaf);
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
    _open(kind, split: split);
  }

  // ---- billentyűk ----

  // A munkaterület billentyűi. A szerkesztő az Alt és Ctrl+Shift kombinációkat
  // továbbengedi ide (ignored), így a fenti lapkezelés minden fókusznál működik.
  KeyEventResult _onRootKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final hk = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (hk.isControlPressed && hk.isShiftPressed) {
      if (key == LogicalKeyboardKey.keyP) {
        _togglePalette();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (hk.isAltPressed) {
      return _altKey(key, hk.isShiftPressed)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (_tab(_focused).kind == _Kind.settings &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter)) {
      widget.onReconnect();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _altKey(LogicalKeyboardKey key, bool shift) {
    _Dir? dir;
    if (key == LogicalKeyboardKey.keyH) dir = _Dir.left;
    if (key == LogicalKeyboardKey.keyJ) dir = _Dir.down;
    if (key == LogicalKeyboardKey.keyK) dir = _Dir.up;
    if (key == LogicalKeyboardKey.keyL) dir = _Dir.right;
    if (dir != null) {
      if (shift) {
        _moveFocused(dir);
      } else {
        _focusDir(dir);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.keyC) {
      _closeFocused();
      return true;
    }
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
        _focusNum(i + 1);
        return true;
      }
    }
    return false;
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
    return Focus(
      focusNode: _root,
      onKeyEvent: _onRootKey,
      child: Stack(
        children: [
          Positioned.fill(child: _buildNode(_layout, cs)),
          if (_palette) ..._buildPalette(cs),
        ],
      ),
    );
  }

  Widget _buildNode(_Node n, ColorScheme cs) {
    if (n is _Leaf) return _buildPane(_tab(n.tabId), cs);
    final s = n as _Split;
    final kids = [
      Expanded(child: _buildNode(s.a, cs)),
      Expanded(child: _buildNode(s.b, cs)),
    ];
    return s.horizontal ? Row(children: kids) : Column(children: kids);
  }

  Widget _buildPane(_Tab tab, ColorScheme cs) {
    final focused = tab.id == _focused;
    final body = switch (tab.kind) {
      _Kind.journal => VimEditor(
          key: _journalKey,
          drive: widget.drive,
          focus: _journalFocus,
        ),
      _Kind.settings => _SettingsPage(onReconnect: widget.onReconnect),
    };
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (tab.id != _focused) _setFocused(tab.id);
      },
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: focused ? cs.primary : cs.outlineVariant,
          ),
        ),
        child: Column(
          children: [
            Container(
              height: 22,
              width: double.infinity,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              color: focused ? cs.primaryContainer : cs.surfaceContainerHighest,
              child: Text(
                "${tab.num ?? "–"}  ${_kindTitle(tab.kind)}",
                style: TextStyle(
                  fontSize: 12,
                  color: focused ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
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
              Text("nyitva",
                  style: TextStyle(fontSize: 12, color: cs.outline)),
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
                        "Enter: jobbra nyit · o: itt nyit · Esc: bezár",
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

// Példa lap: egyelőre csak a fiók újrakötése
class _SettingsPage extends StatelessWidget {
  const _SettingsPage({required this.onReconnect});

  final Future<void> Function() onReconnect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("Beállítások", style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () => onReconnect(),
            child: const Text("Fiók újrakötése"),
          ),
          const SizedBox(height: 8),
          Text(
            "Enter fókuszban: fiók újrakötése",
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
