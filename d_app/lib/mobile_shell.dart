import "dart:convert";

import "package:flutter/material.dart";

import "auth/auth_gate.dart";
import "auth/auth_screens.dart";
import "cloud/drive_client.dart";
import "config.dart";
import "mobile_editor.dart";
import "ui.dart";

// Mobil keret: a felső szélen lehúzható parancs menü (Obsidian-szerű),
// amiből lapot lehet váltani. A napló végig él (IndexedStack), így váltáskor
// nem töltődik újra és nem vész el a szerkesztés.

enum _Page { journal, settings }

const double _handleHeight = 26;
const double _panelRadius = 18;

class MobileShell extends StatefulWidget {
  const MobileShell({super.key, required this.drive, required this.onReconnect});

  final DriveClient drive;
  final Future<void> Function() onReconnect;

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  _Page _page = _Page.journal;
  bool _menuOpen = false;
  double _drag = 0; // a lehúzás összege a fogantyún
  final ValueNotifier<bool> _active = ValueNotifier(true); // görgetés / írás
  final MobileEditorController _editor = MobileEditorController();

  @override
  void dispose() {
    _active.dispose();
    _editor.dispose();
    super.dispose();
  }

  void _openMenu() {
    FocusManager.instance.primaryFocus?.unfocus(); // billentyűzet el
    setState(() => _menuOpen = true);
  }

  void _closeMenu() => setState(() => _menuOpen = false);

  void _go(_Page p) {
    setState(() {
      _page = p;
      _menuOpen = false;
    });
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
            ],
          ),
          // lehúzó fogantyú: csak a függőleges húzást figyeli, a koppintás
          // átmegy a szövegmezőnek
          Positioned(
            left: 0,
            right: 0,
            top: safeTop,
            height: _handleHeight,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragStart: (_) => _drag = 0,
              onVerticalDragUpdate: (d) {
                _drag += d.delta.dy;
                if (_drag > 28 && !_menuOpen) _openMenu();
              },
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: GrabHandle(),
                  ),
                ),
              ),
            ),
          ),
          // oldalsáv ikon: csak görgetés / írás közben
          Positioned(
            left: 6,
            top: safeTop + 4,
            child: ListenableBuilder(
              listenable: Listenable.merge([_active, _editor.sideOpen]),
              builder: (_, __) {
                final show = _active.value &&
                    !_editor.sideOpen.value &&
                    !_menuOpen &&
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
          // háttér: koppintásra zár
          if (_menuOpen)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeMenu,
                child: const ColoredBox(color: Color(0x73000000)),
              ),
            ),
          // a lecsúszó parancs menü
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: IgnorePointer(
              ignoring: !_menuOpen,
              child: AnimatedSlide(
                offset: _menuOpen ? Offset.zero : const Offset(0, -1.2),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: GestureDetector(
                  // felfelé húzásra zár
                  onVerticalDragUpdate: (d) {
                    if (d.delta.dy < -6) _closeMenu();
                  },
                  child: _buildPanel(cs, safeTop),
                ),
              ),
            ),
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(_panelRadius + 6)),
        border: Border(
            bottom: BorderSide(color: Colors.white.withValues(alpha: 0.07))),
        boxShadow: softShadow(blur: 34, dy: 12, alpha: 0.55),
      ),
      padding: EdgeInsets.only(top: safeTop + 10, bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(Icons.edit_note, "Napló", _Page.journal),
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
