import "dart:convert";

import "package:flutter/material.dart";

import "auth/auth_gate.dart";
import "auth/auth_screens.dart";
import "cloud/drive_client.dart";
import "config.dart";
import "define_store.dart";
import "mobile_editor.dart";
import "music/music_page.dart";
import "music/music_widgets.dart";
import "ui.dart";
import "update.dart";

// Mobil keret: a felső szélen lehúzható parancs menü (Obsidian-szerű),
// amiből lapot lehet váltani. A napló végig él (IndexedStack), így váltáskor
// nem töltődik újra és nem vész el a szerkesztés.

enum _Page { journal, settings, music }

const double _handleHeight = 26; // a beállítások felső helye
const double _panelRadius = 18;
const double _menuHeight = 170; // a lehúzott parancs menü magassága (státuszsáv nélkül)

class MobileShell extends StatefulWidget {
  const MobileShell({super.key, required this.drive, required this.onReconnect});

  final DriveClient drive;
  final Future<void> Function() onReconnect;

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell>
    with SingleTickerProviderStateMixin {
  _Page _page = _Page.journal;
  // 0 = zárva, 1 = teljesen lent; húzás közben az ujjat követi
  late final AnimationController _menu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  double _extent = 190; // a panel becsült magassága az ujj követéséhez
  final ValueNotifier<bool> _active = ValueNotifier(true); // görgetés / írás
  final MobileEditorController _editor = MobileEditorController();

  bool get _menuOpen => !_menu.isDismissed;

  @override
  void initState() {
    super.initState();
    _menu.addStatusListener((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _menu.dispose();
    _active.dispose();
    _editor.dispose();
    super.dispose();
  }

  void _settle(bool open, {double velocity = 0}) {
    final remaining = open ? 1 - _menu.value : _menu.value;
    final ms = (120 + 220 * remaining).round();
    _menu.animateTo(
      open ? 1 : 0,
      duration: Duration(milliseconds: ms),
      curve: open ? Curves.easeOutCubic : Curves.easeInCubic,
    );
  }

  void _openMenu() {
    FocusManager.instance.primaryFocus?.unfocus(); // billentyűzet el
    _settle(true);
  }

  void _closeMenu() => _settle(false);

  // húzás: a panel követi az ujjat, elengedéskor a sebesség / a távolság dönt
  void _dragStart(DragStartDetails d) {
    _menu.stop();
    if (_menu.isDismissed) FocusManager.instance.primaryFocus?.unfocus();
  }

  void _dragUpdate(DragUpdateDetails d) {
    final v = _menu.value + d.delta.dy / _extent;
    _menu.value = v < 0 ? 0 : (v > 1 ? 1 : v);
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v > 350) {
      _settle(true);
    } else if (v < -350) {
      _settle(false);
    } else {
      _settle(_menu.value > 0.4);
    }
  }

  void _go(_Page p) {
    setState(() => _page = p);
    _closeMenu();
  }

  void _changePin() {
    final drive = widget.drive;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => PinSetupScreen(
        onSaved: (pin) async {
          await drive.write(kPinPath, jsonEncode({"pin": pin}));
          if (ctx.mounted) Navigator.of(ctx).pop();
        },
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final safeTop = MediaQuery.of(context).padding.top;
    _extent = safeTop + _menuHeight;
    return PopScope(
      // vissza gomb: előbb a menüt zárja, a beállításokból a naplóra lép
      canPop: !_menuOpen && _page == _Page.journal,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_menuOpen) {
          _closeMenu();
        } else {
          _go(_Page.journal);
        }
      },
      child: Stack(
        children: [
          IndexedStack(
            index: _page.index,
            children: [
              MobileEditor(
                  drive: widget.drive, active: _active, controller: _editor),
              _SettingsView(
                onReconnect: widget.onReconnect,
                onChangePin: _changePin,
              ),
              MusicPage(drive: widget.drive),
            ],
          ),
          // mini lejátszó: a képernyő alján; a billentyűzet alatt és a zene-oldalon
          // nincs. A zene-oldal saját lejátszó-panelt mutat.
          if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
              _page != _Page.music)
            Positioned(
              left: 8,
              right: 8,
              bottom: MediaQuery.paddingOf(context).bottom + 8,
              child: MusicMiniBar(onOpen: () => _go(_Page.music)),
            ),
          // lehúzó zóna: a képernyő felső sávjából indított lehúzás nyitja a
          // menüt; a koppintás átmegy a szövegmezőnek
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: safeTop + 64,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragStart: _dragStart,
              onVerticalDragUpdate: _dragUpdate,
              onVerticalDragEnd: _dragEnd,
            ),
          ),
          // oldalsáv ikon: a naplón mindig látszik (zárt oldalsáv / menü esetén)
          Positioned(
            left: 6,
            top: safeTop + 4,
            child: ListenableBuilder(
              listenable: Listenable.merge([_editor.sideOpen, _menu]),
              builder: (_, __) {
                final show = !_editor.sideOpen.value &&
                    _menu.isDismissed &&
                    _page == _Page.journal;
                return IgnorePointer(
                  ignoring: !show,
                  child: AnimatedOpacity(
                    opacity: show ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh.withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        boxShadow: softShadow(blur: 14, dy: 4, alpha: 0.35),
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => _editor.openSidebar?.call(),
                          child: const Padding(
                            padding: EdgeInsets.all(9),
                            child: Icon(Icons.view_sidebar_outlined, size: 20),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          // háttér + a lecsúszó parancs menü: az animáció értéke követi az ujjat
          AnimatedBuilder(
            animation: _menu,
            builder: (ctx, _) {
              final t = _menu.value;
              if (t <= 0) return const SizedBox.shrink();
              return Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _closeMenu,
                      onVerticalDragStart: _dragStart,
                      onVerticalDragUpdate: _dragUpdate,
                      onVerticalDragEnd: _dragEnd,
                      child: ColoredBox(
                          color: Colors.black.withValues(alpha: 0.5 * t)),
                    ),
                  ),
                  Positioned.fill(
                    child: Center(
                      child: Opacity(
                        opacity: t,
                        child: Transform.scale(
                          scale: 0.96 + 0.04 * t,
                          child: _buildPanel(cs),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPanel(ColorScheme cs) {
    return _CommandPalette(current: _page, onPick: _go);
  }
}

class _PaletteCommand {
  const _PaletteCommand(this.icon, this.label, this.page);

  final IconData icon;
  final String label;
  final _Page page;
}

const _kPaletteCommands = <_PaletteCommand>[
  _PaletteCommand(Icons.edit_note, "Napló", _Page.journal),
  _PaletteCommand(Icons.music_note_outlined, "Zene", _Page.music),
  _PaletteCommand(Icons.settings_outlined, "Beállítások", _Page.settings),
];

// Parancs paletta: a képernyő közepén, keresőmezővel. A találatok fuzzy
// rangsorban (fuzzyScore), Enterre az első találat nyílik meg.
class _CommandPalette extends StatefulWidget {
  const _CommandPalette({required this.current, required this.onPick});

  final _Page current;
  final void Function(_Page) onPick;

  @override
  State<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<_CommandPalette> {
  final TextEditingController _q = TextEditingController();
  String _query = "";

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<_PaletteCommand> get _results {
    if (_query.trim().isEmpty) return _kPaletteCommands;
    final scored = [
      for (final c in _kPaletteCommands) (c, fuzzyScore(c.label, _query)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    // a fuzzyScore nemtalálatnál negatív értéket ad
    return [for (final s in scored) if (s.$2 > 0) s.$1];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final res = _results;
    final width = (MediaQuery.sizeOf(context).width - 32).clamp(0, 360).toDouble();
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: width,
        constraints: const BoxConstraints(maxHeight: 360),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(_panelRadius + 6),
          border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          boxShadow: softShadow(blur: 34, dy: 12, alpha: 0.55),
        ),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _q,
              autofocus: true,
              textInputAction: TextInputAction.go,
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: (_) {
                if (res.isNotEmpty) widget.onPick(res.first.page);
              },
              decoration: fieldDecoration(cs, hint: "Keresés…"),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: res.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text("Nincs találat",
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [for (final c in res) _tile(cs, c)],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(ColorScheme cs, _PaletteCommand c) {
    final selected = widget.current == c.page;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => widget.onPick(c.page),
        child: Ink(
          decoration: selected ? selectedTileDecoration() : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(c.icon,
                  size: 21, color: selected ? kAccent : cs.onSurfaceVariant),
              const SizedBox(width: 14),
              Text(
                c.label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Beállítások (mint asztalon): fiók újrakötése, PIN változtatása
class _SettingsView extends StatelessWidget {
  const _SettingsView({required this.onReconnect, required this.onChangePin});

  final Future<void> Function() onReconnect;
  final VoidCallback onChangePin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    Widget item(IconData icon, String label, VoidCallback onTap, {bool last = false}) =>
        Column(
          children: [
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  children: [
                    Icon(icon, size: 21, color: cs.onSurfaceVariant),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Text(label, style: const TextStyle(fontSize: 16))),
                    Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
            ),
            if (!last)
              Divider(
                  height: 1,
                  indent: 51,
                  color: Colors.white.withValues(alpha: 0.06)),
          ],
        );

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, _handleHeight + 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 18),
                child: Text("Beállítások",
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                child: Text("FIÓK",
                    style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant)),
              ),
              Container(
                decoration: surfaceDecoration(cs, shadow: false),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      item(Icons.sync, "Fiók újrakötése", () => onReconnect()),
                      item(Icons.pin_outlined, "PIN változtatása", onChangePin),
                      item(Icons.system_update_alt, "Update App",
                          () => runUpdateCheck(context), last: true),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
