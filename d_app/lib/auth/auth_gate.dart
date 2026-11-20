import "dart:convert";
import "dart:io";

import "package:flutter/material.dart";
import "package:path_provider/path_provider.dart";

import "../cloud/drive_client.dart";
import "../cloud/google_session.dart";
import "../cloud/open_url.dart";
import "auth_screens.dart";

enum _Stage { loading, connect, pinSetup, pinLock, done, error }

const kPinPath = "profile/pin.json";

// Indítási lánc:
// 1. van-e helyi refresh token? ha nincs → fiók összekötése
// 2. van-e PIN a Drive-on (D/profile/pin.json)? ha nincs → PIN beállítása
// 3. különben PIN bekérése → app
// Fiók-összekötés után a PIN-beállítás a következő lépés; ha már volt PIN,
// az indításkor mindig bekérjük.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.builder});

  // a második paraméter: fiók újrakötése (a beállításokból is hívható)
  final Widget Function(DriveClient drive, Future<void> Function() reconnect)
      builder;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  _Stage _stage = _Stage.loading;
  String _error = "";
  DriveClient? _drive;
  String? _pin; // a Drive-on tárolt PIN, belépéskor ehhez hasonlítunk
  List<Browser> _browsers = const []; // Linuxon a böngésző-választóhoz

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _stage = _Stage.loading);
    try {
      final token = await _readRefreshToken();
      if (token == null) {
        _browsers = await linuxBrowsers();
        if (!mounted) return;
        setState(() => _stage = _Stage.connect);
        return;
      }
      await _enter(GoogleSession(token));
    } catch (e) {
      _fail(e);
    }
  }

  // Összekötés: böngésző, majd a token helyi mentése.
  Future<void> _connect(UrlOpener open) async {
    setState(() => _stage = _Stage.loading);
    try {
      final session = await GoogleSession.connect(open);
      await _saveRefreshToken(session.refreshToken);
      await _enter(session);
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _enter(GoogleSession session) async {
    final drive = DriveClient(session);
    final raw = await drive.read(kPinPath);
    if (!mounted) return;
    _drive = drive;
    if (raw == null) {
      setState(() => _stage = _Stage.pinSetup);
    } else {
      _pin = jsonDecode(raw)["pin"] as String?;
      setState(() => _stage = _Stage.pinLock);
    }
  }

  Future<void> _savePin(String pin) async {
    setState(() => _stage = _Stage.loading);
    try {
      await _drive!.write(kPinPath, jsonEncode({"pin": pin}));
      _pin = pin;
      if (mounted) setState(() => _stage = _Stage.done);
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    if (!mounted) return;
    setState(() {
      _error = e.toString();
      _stage = _Stage.error;
    });
  }

  Future<void> _reconnect() async {
    final file = File(await _accountPath());
    if (await file.exists()) await file.delete();
    _drive = null;
    _pin = null;
    await _start();
  }

  // Helyi fájl: a refresh token (gépenként, nem a Drive-on).
  Future<String> _accountPath() async {
    final dir = await getApplicationSupportDirectory();
    await Directory("${dir.path}/d").create(recursive: true);
    return "${dir.path}/d/account.json";
  }

  Future<String?> _readRefreshToken() async {
    final file = File(await _accountPath());
    if (!await file.exists()) return null;
    return jsonDecode(await file.readAsString())["refresh_token"] as String?;
  }

  Future<void> _saveRefreshToken(String token) async {
    await File(await _accountPath())
        .writeAsString(jsonEncode({"refresh_token": token}));
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _Stage.loading:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case _Stage.connect:
        return ConnectAccountScreen(browsers: _browsers, onConnect: _connect);
      case _Stage.pinSetup:
        return PinSetupScreen(onSaved: _savePin);
      case _Stage.pinLock:
        return PinLockScreen(
          verify: (input) => input == _pin,
          onUnlocked: () => setState(() => _stage = _Stage.done),
        );
      case _Stage.done:
        return widget.builder(_drive!, _reconnect);
      case _Stage.error:
        return AuthErrorScreen(
          message: _error,
          onRetry: _start,
          onReconnect: _reconnect,
        );
    }
  }
}
