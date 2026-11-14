import "dart:async";
import "dart:convert";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:flutter/material.dart";

import "pcloud_api.dart";

// Prototípus: bejelentkezés → PIN (beállítás vagy megadás) → napló.
// Útvonalak a pCloud gyökerében.
const String kDir = "/D";
const String kProfileDir = "/D_profile";
const String kPinPath = "/D_profile/pin.txt";
const String kDiaryPath = "/D/appdata/napló/napló.txt";

enum _Step { login, pinSetup, pinEntry, diary }

class CloudGate extends StatefulWidget {
  const CloudGate({super.key});

  @override
  State<CloudGate> createState() => _CloudGateState();
}

class _CloudGateState extends State<CloudGate> {
  final _api = PCloudApi();
  _Step _step = _Step.login;
  bool _busy = false;
  String? _error;

  String _pinSalt = "";
  String _pinHash = "";

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: _busy
                  ? const Center(child: CircularProgressIndicator())
                  : _buildStep(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case _Step.login:
        return _LoginForm(onSubmit: _login, error: _error);
      case _Step.pinSetup:
        return _PinForm(
          title: "Új PIN (4+ számjegy)",
          confirm: true,
          onSubmit: _setPin,
          error: _error,
        );
      case _Step.pinEntry:
        return _PinForm(
          title: "PIN",
          confirm: false,
          onSubmit: _checkPin,
          error: _error,
        );
      case _Step.diary:
        return DiaryView(api: _api);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login(String email, String password) {
    return _run(() async {
      await _api.login(email, password);
      await _api.createFolder(kDir);
      await _api.createFolder(kProfileDir);
      final pin = await _api.readText(kPinPath);
      if (pin == null) {
        _step = _Step.pinSetup;
      } else {
        final lines = pin.split("\n");
        _pinSalt = lines[0];
        _pinHash = lines.length > 1 ? lines[1].trim() : "";
        _step = _Step.pinEntry;
      }
    });
  }

  Future<void> _setPin(String pin) {
    return _run(() async {
      if (!RegExp(r"^\d{4,}$").hasMatch(pin)) {
        throw PCloudException(0, "A PIN legalább 4 számjegy legyen");
      }
      final salt = _newSalt();
      final hash = _hash(pin, salt);
      await _api.writeText(kPinPath, "$salt\n$hash");
      _pinSalt = salt;
      _pinHash = hash;
      _step = _Step.diary;
    });
  }

  Future<void> _checkPin(String pin) {
    return _run(() async {
      if (_hash(pin, _pinSalt) != _pinHash) {
        throw PCloudException(0, "Hibás PIN");
      }
      _step = _Step.diary;
    });
  }

  static String _newSalt() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, "0")).join();
  }

  static String _hash(String pin, String salt) {
    return sha256.convert(utf8.encode("$salt:$pin")).toString();
  }
}

class _LoginForm extends StatefulWidget {
  const _LoginForm({required this.onSubmit, this.error});

  final Future<void> Function(String email, String password) onSubmit;
  final String? error;

  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text("pCloud bejelentkezés", style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: "E-mail"),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(labelText: "Jelszó"),
          onSubmitted: (_) => _submit(),
        ),
        if (widget.error != null) ...[
          const SizedBox(height: 8),
          Text(widget.error!, style: const TextStyle(color: Colors.redAccent)),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _submit, child: const Text("Belépés")),
      ],
    );
  }

  void _submit() {
    widget.onSubmit(_email.text.trim(), _password.text);
  }
}

class _PinForm extends StatefulWidget {
  const _PinForm({
    required this.title,
    required this.confirm,
    required this.onSubmit,
    this.error,
  });

  final String title;
  final bool confirm;
  final Future<void> Function(String pin) onSubmit;
  final String? error;

  @override
  State<_PinForm> createState() => _PinFormState();
}

class _PinFormState extends State<_PinForm> {
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  String? _mismatch;

  @override
  void dispose() {
    _pin.dispose();
    _pin2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _pin,
          keyboardType: TextInputType.number,
          obscureText: true,
          decoration: const InputDecoration(labelText: "PIN"),
          onSubmitted: (_) => _submit(),
        ),
        if (widget.confirm) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _pin2,
            keyboardType: TextInputType.number,
            obscureText: true,
            decoration: const InputDecoration(labelText: "PIN újra"),
            onSubmitted: (_) => _submit(),
          ),
        ],
        if (_mismatch != null || widget.error != null) ...[
          const SizedBox(height: 8),
          Text(
            _mismatch ?? widget.error!,
            style: const TextStyle(color: Colors.redAccent),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _submit, child: const Text("OK")),
      ],
    );
  }

  void _submit() {
    if (widget.confirm && _pin.text != _pin2.text) {
      setState(() => _mismatch = "A két PIN nem egyezik");
      return;
    }
    setState(() => _mismatch = null);
    widget.onSubmit(_pin.text);
  }
}

class DiaryView extends StatefulWidget {
  const DiaryView({super.key, required this.api});

  final PCloudApi api;

  @override
  State<DiaryView> createState() => _DiaryViewState();
}

class _DiaryViewState extends State<DiaryView> {
  final _controller = TextEditingController();
  Timer? _saveTimer;
  bool _loaded = false;
  String _status = "Betöltés…";

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final text = await widget.api.readText(kDiaryPath);
      _controller.text = text ?? "";
      setState(() {
        _loaded = true;
        _status = "Betöltve";
      });
    } catch (e) {
      setState(() => _status = "Hiba: $e");
    }
  }

  void _onChanged(String _) {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _save);
    setState(() => _status = "Módosítva…");
  }

  Future<void> _save() async {
    if (!_loaded) return;
    setState(() => _status = "Mentés…");
    try {
      await widget.api.writeText(kDiaryPath, _controller.text);
      setState(() => _status = "Mentve");
    } catch (e) {
      setState(() => _status = "Mentési hiba: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(_status)),
            IconButton(onPressed: _save, icon: const Icon(Icons.save)),
          ],
        ),
        Expanded(
          child: TextField(
            controller: _controller,
            onChanged: _onChanged,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            decoration: const InputDecoration(border: InputBorder.none),
          ),
        ),
      ],
    );
  }
}
