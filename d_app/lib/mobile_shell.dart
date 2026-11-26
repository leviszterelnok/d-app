import "dart:convert";

import "package:flutter/material.dart";

import "auth/auth_gate.dart";
import "auth/auth_screens.dart";
import "cloud/drive_client.dart";
import "config.dart";
import "mobile_editor.dart";
import "music/music_page.dart";
import "music/music_widgets.dart";
import "ui.dart";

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
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: FractionalTranslation(
                      translation: Offset(0, -(1 - t) * 1.02),
                      child: GestureDetector(
                        onVerticalDragStart: _dragStart,
                        onVerticalDragUpdate: _dragUpdate,
                        onVerticalDragEnd: _dragEnd,
                        child: _buildPanel(cs, safeTop),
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

  Widget _buildPanel(ColorScheme cs, double safeTop) {
    Widget item(IconData icon, String label, _Page p) {
      final selected = _page == p;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _go(p),
            child: Ink(
              decoration: selected ? selectedTileDecoration() : null,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Icon(icon,
                      size: 21, color: selected ? kAccent : cs.onSurfaceVariant),
                  const SizedBox(width: 14),
                  Text(
                    label,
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
        ),
      );
    }

    return Container(
      // rögzített magasság: a lehúzott menü a képernyő felső 170 px-e (+ a státuszsáv)
      height: safeTop + _menuHeight,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(_panelRadius + 6)),
        border: Border(
            bottom: BorderSide(color: Colors.white.withValues(alpha: 0.07))),
        boxShadow: softShadow(blur: 34, dy: 12, alpha: 0.55),
      ),
      padding: EdgeInsets.only(top: safeTop + 12, bottom: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          item(Icons.edit_note, "Napló", _Page.journal),
          item(Icons.music_note_outlined, "Zene", _Page.music),
          item(Icons.settings_outlined, "Beállítások", _Page.settings),
          const Padding(
            padding: EdgeInsets.only(top: 12, bottom: 4),
            child: GrabHandle(),
          ),
        ],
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
                      item(Icons.pin_outlined, "PIN változtatása", onChangePin,
                          last: true),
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
