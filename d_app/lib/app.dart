import "package:flutter/foundation.dart";
import "package:flutter/material.dart";

import "auth/auth_gate.dart";
import "cloud/drive_client.dart";
import "desktop_workspace.dart";
import "mobile_shell.dart";
import "ui.dart";

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: buildDarkScheme(),
      ),
      home: AuthGate(
        builder: (drive, reconnect) =>
            EditorPage(drive: drive, onReconnect: reconnect),
      ),
    );
  }
}

class EditorPage extends StatelessWidget {
  const EditorPage({super.key, required this.drive, required this.onReconnect});

  final DriveClient drive;
  final Future<void> Function() onReconnect;

  @override
  Widget build(BuildContext context) {
    // Mobilon egyszerű szövegmező (billentyűzet nyílik), asztalon a lapos munkaterület.
    final mobile = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return Scaffold(
      body: mobile
          ? MobileShell(drive: drive, onReconnect: onReconnect)
          : DesktopWorkspace(drive: drive, onReconnect: onReconnect),
    );
  }
}
