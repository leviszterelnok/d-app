import "package:flutter/material.dart";
import "package:flutter/services.dart";

// Közös váz a három belépési képernyőnek.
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

// 1. Fiók összekötése.
class ConnectAccountScreen extends StatefulWidget {
  const ConnectAccountScreen({super.key, required this.onConnected});

  final VoidCallback onConnected;

  @override
  State<ConnectAccountScreen> createState() => _ConnectAccountScreenState();
}

class _ConnectAccountScreenState extends State<ConnectAccountScreen> {
  bool _busy = false;

  Future<void> _connect() async {
    setState(() => _busy = true);
    // TODO: valódi OAuth (PKCE, loopback redirect) ide kerül.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    widget.onConnected();
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: "Fiók összekötése",
      subtitle: "A napló és a beállítások a felhőben tárolódnak.",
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
    required this.expectedPin,
    required this.onUnlocked,
  });

  final String expectedPin;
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
    if (_controller.text == widget.expectedPin) {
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
