import "package:flutter/material.dart";

import "auth_screens.dart";

enum _AuthStage { connect, pinSetup, pinLock, done }

// Belépési lánc: fiók összekötése → PIN beállítása → PIN bekérése → app.
// Prototípus: az állapot csak memóriában él, indításkor újra a fióknál kezdünk.
// Később a perzisztált állapot alapján indul a megfelelő lépés (pl. pinLock).
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.child});

  final Widget child;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  _AuthStage _stage = _AuthStage.connect;
  String? _pin;

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _AuthStage.connect:
        return ConnectAccountScreen(
          onConnected: () => setState(() => _stage = _AuthStage.pinSetup),
        );
      case _AuthStage.pinSetup:
        return PinSetupScreen(
          onSaved: (pin) => setState(() {
            _pin = pin;
            // Beállítás után nem kérjük újra a PIN-t.
            _stage = _AuthStage.done;
          }),
        );
      case _AuthStage.pinLock:
        return PinLockScreen(
          expectedPin: _pin ?? "",
          onUnlocked: () => setState(() => _stage = _AuthStage.done),
        );
      case _AuthStage.done:
        return widget.child;
    }
  }
}
