import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "../cloud/open_url.dart";
import "../widgets/copyable_error.dart";

// Közös váz a belépési képernyőknek.
class _AuthFrame extends StatelessWidget {
  const _AuthFrame({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// 1. Fiók összekötése (Google-bejelentkezés).
class ConnectAccountScreen extends StatefulWidget {
  const ConnectAccountScreen({
    super.key,
    required this.browsers,
    required this.onConnect,
  });

  // Linuxon a telepített böngészők; üres, ha nincs választó.
  final List<Browser> browsers;
  final Future<void> Function(UrlOpener open) onConnect;

  @override
  State<ConnectAccountScreen> createState() => _ConnectAccountScreenState();
}

class _ConnectAccountScreenState extends State<ConnectAccountScreen> {
  bool _busy = false;

  // Linuxon először böngésző-választó; más platformon az alapértelmezett.
  Future<void> _connect() async {
    var opener = defaultOpener;
    if (widget.browsers.isNotEmpty) {
      final choice = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text("Melyik böngészőben jelentkezz be?"),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, -1),
              child: const Text("Alapértelmezett"),
            ),
            for (var i = 0; i < widget.browsers.length; i++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, i),
                child: Text(widget.browsers[i].name),
              ),
          ],
        ),
      );
      if (choice == null) return; // bezárva
      if (choice >= 0) opener = widget.browsers[choice].open;
    }
    setState(() => _busy = true);
    await widget.onConnect(opener);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: "Fiók összekötése",
      subtitle: "A napló és a beállítások a Google Drive-on tárolódnak.",
      children: [
        FilledButton.icon(
          onPressed: _busy ? null : _connect,
          icon: const Icon(Icons.cloud_outlined),
          label: Text(_busy ? "Összekötés…" : "Google Drive összekötése"),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ],
    );
  }
}

// 2. PIN beállítása (4+ számjegy), két lépésben.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key, required this.onSaved});

  final ValueChanged<String> onSaved;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  static const int _minLen = 4;

  final _controller = TextEditingController();
  String? _first;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text;
    if (value.length < _minLen) return;

    if (_first == null) {
      setState(() {
        _first = value;
        _error = null;
        _controller.clear();
      });
      return;
    }

    if (value == _first) {
      widget.onSaved(value);
    } else {
      setState(() {
        _error = "A két PIN nem egyezik, próbáld újra.";
        _first = null;
        _controller.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirming = _first != null;
    return _AuthFrame(
      title: confirming ? "PIN megerősítése" : "PIN beállítása",
      subtitle: "Legalább $_minLen számjegy. Az app indításakor ezt kéri.",
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, letterSpacing: 8),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(12),
          ],
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: "••••",
            errorText: _error,
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _controller.text.length >= _minLen ? _submit : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(confirming ? "Mentés" : "Tovább"),
        ),
      ],
    );
  }
}

// 3. PIN bekérése indításkor.
class PinLockScreen extends StatefulWidget {
  const PinLockScreen({
    super.key,
    required this.verify,
    required this.onUnlocked,
  });

  final bool Function(String pin) verify;
  final VoidCallback onUnlocked;

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.verify(_controller.text)) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = "Hibás PIN.";
        _controller.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: "PIN megadása",
      subtitle: "Add meg a PIN-kódodat a folytatáshoz.",
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, letterSpacing: 8),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: "••••",
            errorText: _error,
          ),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: const Text("Belépés"),
        ),
      ],
    );
  }
}

// Hiba (pl. nincs hálózat): újrapróbálás vagy új összekötés.
class AuthErrorScreen extends StatelessWidget {
  const AuthErrorScreen({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onReconnect,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onReconnect;

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: "Nem sikerült a kapcsolódás",
      subtitle: "Próbáld újra, vagy kösd össze újra a fiókot.",
      children: [
        CopyableError(message: message),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onRetry,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: const Text("Újra"),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: onReconnect,
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: const Text("Fiók újrakötése"),
        ),
      ],
    );
  }
}
