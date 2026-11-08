import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'todo_reminders.dart';
import 'todo_workspace.dart';
import 'novident_text_editor.dart';
import 'workspace_storage.dart';
import 'workspace_todo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await TodoReminderService.instance.initialize();
  } catch (error) {
    TodoReminderService.instance.error.value = error;
  }
  if (Platform.isLinux && _mobilePreview) {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: Size(430, 932),
        minimumSize: Size(390, 720),
        title: 'D — Android előnézet',
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const DApp());
}

const _mobilePreview = bool.fromEnvironment('D_MOBILE_PREVIEW');

enum PaletteChoice {
  porcelain,
  graphite,
  sage,
  ocean,
  lavender,
  terracotta,
  rose,
  midnight,
}

@immutable
class DPalette {
  const DPalette({
    required this.name,
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.accentSoft,
    required this.dark,
  });

  final String name;
  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color line;
  final Color accent;
  final Color accentSoft;
  final bool dark;

  static DPalette of(PaletteChoice choice) => switch (choice) {
    PaletteChoice.porcelain => const DPalette(
      name: 'Porcelán',
      background: Color(0xFFF8F7F4),
      surface: Color(0xFFFFFEFC),
      ink: Color(0xFF252520),
      muted: Color(0xFF79776F),
      line: Color(0xFFE9E6DF),
      accent: Color(0xFF586657),
      accentSoft: Color(0xFFEEF0EA),
      dark: false,
    ),
    PaletteChoice.graphite => const DPalette(
      name: 'Grafit',
      background: Color(0xFF191A1A),
      surface: Color(0xFF202120),
      ink: Color(0xFFF2F1EC),
      muted: Color(0xFFA3A39C),
      line: Color(0xFF343633),
      accent: Color(0xFFC7C9B9),
      accentSoft: Color(0xFF30332E),
      dark: true,
    ),
    PaletteChoice.sage => const DPalette(
      name: 'Zsálya',
      background: Color(0xFFF2F4F0),
      surface: Color(0xFFFAFBF8),
      ink: Color(0xFF25302A),
      muted: Color(0xFF727F76),
      line: Color(0xFFE1E7E0),
      accent: Color(0xFF597766),
      accentSoft: Color(0xFFE7EEE8),
      dark: false,
    ),
    PaletteChoice.ocean => const DPalette(
      name: 'Óceán',
      background: Color(0xFFEAF3F6),
      surface: Color(0xFFF7FBFC),
      ink: Color(0xFF17313C),
      muted: Color(0xFF607A83),
      line: Color(0xFFD4E3E8),
      accent: Color(0xFF167C9A),
      accentSoft: Color(0xFFDAEDF2),
      dark: false,
    ),
    PaletteChoice.lavender => const DPalette(
      name: 'Levendula',
      background: Color(0xFFF2EFF8),
      surface: Color(0xFFFCFAFF),
      ink: Color(0xFF2C2539),
      muted: Color(0xFF7A708B),
      line: Color(0xFFE4DDEF),
      accent: Color(0xFF8064AD),
      accentSoft: Color(0xFFEDE5F7),
      dark: false,
    ),
    PaletteChoice.terracotta => const DPalette(
      name: 'Terrakotta',
      background: Color(0xFFF7F0EA),
      surface: Color(0xFFFFFCF8),
      ink: Color(0xFF39291F),
      muted: Color(0xFF837063),
      line: Color(0xFFEADDD2),
      accent: Color(0xFFAB5F42),
      accentSoft: Color(0xFFF2E2D9),
      dark: false,
    ),
    PaletteChoice.rose => const DPalette(
      name: 'Rózsa',
      background: Color(0xFFF8EFF1),
      surface: Color(0xFFFFF9FA),
      ink: Color(0xFF38252D),
      muted: Color(0xFF836E76),
      line: Color(0xFFEBDDE2),
      accent: Color(0xFFA25270),
      accentSoft: Color(0xFFF4E4EA),
      dark: false,
    ),
    PaletteChoice.midnight => const DPalette(
      name: 'Éjfél',
      background: Color(0xFF121923),
      surface: Color(0xFF1C2633),
      ink: Color(0xFFEDF3FC),
      muted: Color(0xFF9CAAB9),
      line: Color(0xFF303C4B),
      accent: Color(0xFF78B9E6),
      accentSoft: Color(0xFF26394A),
      dark: true,
    ),
  };

  ThemeData toTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: dark ? Brightness.dark : Brightness.light,
      surface: surface,
    ).copyWith(
      primary: accent,
      onPrimary: dark ? const Color(0xFF171715) : Colors.white,
      surface: surface,
      onSurface: ink,
      outline: line,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      dividerColor: line,
      splashFactory: NoSplash.splashFactory,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: TextStyle(color: surface, fontSize: 13),
      ),
      textTheme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
      ).textTheme.apply(bodyColor: ink, displayColor: ink),
    );
  }
}

class _MobilePreviewStorage implements WorkspaceStorage {
  final _profile = <String, dynamic>{'theme': 'porcelain'};
  final _appData = <String, dynamic>{};
  static const _location = WorkspaceLocation(value: 'mobile-preview');

  @override
  Map<String, dynamic> get signedInIdentity => const {'name': 'Előnézet'};

  @override
  Future<String?> loadCachedTheme() async => 'porcelain';

  @override
  Future<void> saveCachedTheme(String theme) async {}

  @override
  Future<bool> hasSavedSession() async => true;

  @override
  Future<WorkspaceLocation?> restoreLocation() async => _location;

  @override
  Future<List<WorkspaceFile>> listFiles(
    WorkspaceLocation location, {
    String? parentId,
  }) async => [];

  @override
  Future<Map<String, dynamic>> loadProfile(WorkspaceLocation location) async =>
      Map<String, dynamic>.from(_profile);

  @override
  Future<Map<String, dynamic>> loadAppData(WorkspaceLocation location) async =>
      Map<String, dynamic>.from(_appData);

  @override
  Future<void> saveProfile(
    WorkspaceLocation location,
    Map<String, dynamic> profile,
  ) async {
    _profile
      ..clear()
      ..addAll(profile);
  }

  @override
  Future<void> saveAppData(
    WorkspaceLocation location,
    Map<String, dynamic> appData,
  ) async {
    _appData
      ..clear()
      ..addAll(appData);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class DApp extends StatefulWidget {
  const DApp({this.storage, super.key});

  final WorkspaceStorage? storage;

  @override
  State<DApp> createState() => _DAppState();
}

class _DAppState extends State<DApp> {
  PaletteChoice _paletteChoice = PaletteChoice.porcelain;
  late final WorkspaceStorage _storage;
  WorkspaceLocation? _pendingLocation;
  Map<String, dynamic> _cloudProfile = {};
  bool _checkingSession = true;
  bool _hasSession = false;
  bool _unlocked = false;
  bool _settingPin = false;
  bool _sharedPinExists = false;
  bool _resetSharedPinAfterLogin = false;
  bool _busy = false;
  String? _authError;

  @override
  void initState() {
    super.initState();
    if (_mobilePreview && widget.storage == null) {
      _storage = _MobilePreviewStorage();
      _cloudProfile = const {'theme': 'porcelain'};
      _hasSession = true;
      _unlocked = true;
      _checkingSession = false;
    } else {
      _storage = widget.storage ?? WorkspaceStorage();
      _checkSession();
    }
  }

  Future<void> _checkSession() async {
    try {
      final cachedTheme = await _storage.loadCachedTheme();
      final choice = PaletteChoice.values.where(
        (item) => item.name == cachedTheme,
      );
      if (choice.isNotEmpty && mounted) {
        setState(() => _paletteChoice = choice.first);
      }
      final hasSession = await _storage.hasSavedSession();
      if (!mounted) return;
      setState(() {
        _hasSession = hasSession;
        _checkingSession = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _authError = error.toString();
        _checkingSession = false;
      });
    }
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _authError = null;
    });
    try {
      final location = await _storage.chooseLocation();
      if (location == null) return;
      await _storage.saveLocation(location);
      await _loadPaletteFromDrive(location);
      final sharedPinExists =
          !_resetSharedPinAfterLogin && await _storage.hasSharedPin(location);
      if (!mounted) return;
      setState(() {
        _pendingLocation = location;
        _sharedPinExists = sharedPinExists;
        _settingPin = true;
      });
    } catch (error) {
      if (mounted) setState(() => _authError = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createPin(String pin) async {
    setState(() {
      _busy = true;
      _authError = null;
    });
    try {
      final location = _pendingLocation;
      if (location == null) {
        throw const WorkspaceStorageException(
          'Hiányzik a Drive-kapcsolat. Jelentkezz be újra.',
        );
      }
      if (_resetSharedPinAfterLogin) {
        await _storage.replaceSharedPin(location, pin);
      } else {
        await _storage.establishSharedPin(location, pin);
      }
      await _storage.saveSessionWithPin(pin);
      if (!mounted) return;
      setState(() {
        _hasSession = true;
        _unlocked = true;
        _settingPin = false;
        _resetSharedPinAfterLogin = false;
      });
    } catch (error) {
      if (mounted) setState(() => _authError = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlock(String pin) async {
    setState(() {
      _busy = true;
      _authError = null;
    });
    try {
      final location = await _storage.unlockSession(pin);
      try {
        await _loadPaletteFromDrive(location);
      } catch (error) {
        if (mounted) setState(() => _authError = error.toString());
      }
      if (!mounted) return;
      setState(() => _unlocked = true);
    } catch (error) {
      if (mounted) setState(() => _authError = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadPaletteFromDrive(WorkspaceLocation location) async {
    final profile = await _storage.loadProfile(location);
    final appData = await _storage.loadAppData(location);
    const appDataKeys = [
      'todos',
      'recentFiles',
      'favoriteFiles',
      'wallpaperImageFileId',
    ];
    var migrateAppData = false;
    for (final key in appDataKeys) {
      if (!appData.containsKey(key) && profile.containsKey(key)) {
        appData[key] = profile[key];
        migrateAppData = true;
      }
    }
    if (migrateAppData) await _storage.saveAppData(location, appData);
    var migrateProfile = false;
    for (final key in appDataKeys) {
      migrateProfile = profile.remove(key) != null || migrateProfile;
    }
    if (migrateProfile) await _storage.saveProfile(location, profile);
    _cloudProfile = {...profile, ...appData};
    final theme = profile['theme'];
    final choice = PaletteChoice.values.where((item) => item.name == theme);
    if (choice.isEmpty) return;
    if (mounted) setState(() => _paletteChoice = choice.first);
    try {
      await _storage.saveCachedTheme(choice.first.name);
    } catch (error) {
      if (mounted) setState(() => _authError = error.toString());
    }
  }

  Future<void> _resetProfile({bool resetSharedPin = false}) async {
    await _storage.clearSavedSession();
    if (!mounted) return;
    setState(() {
      _hasSession = false;
      _unlocked = false;
      _settingPin = false;
      _resetSharedPinAfterLogin = resetSharedPin;
      _authError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = DPalette.of(_paletteChoice);
    return MaterialApp(
      title: 'D',
      debugShowCheckedModeBanner: false,
      theme: palette.toTheme(),
      home:
          _checkingSession
              ? const _AuthLoadingScreen()
              : !_unlocked
              ? _settingPin
                  ? _PinSetupScreen(
                    busy: _busy,
                    error: _authError,
                    existing: _sharedPinExists,
                    onCreatePin: _createPin,
                  )
                  : _hasSession
                  ? _PinUnlockScreen(
                    busy: _busy,
                    error: _authError,
                    onUnlock: _unlock,
                    onResetProfile: _resetProfile,
                    onResetSharedPin: () => _resetProfile(resetSharedPin: true),
                  )
                  : _GoogleWelcomeScreen(
                    busy: _busy,
                    error: _authError,
                    onSignIn: _signIn,
                  )
              : DDesktopShell(
                storage: _storage,
                cloudProfile: _cloudProfile,
                palette: palette,
                paletteChoice: _paletteChoice,
                onPaletteChanged:
                    (choice) => setState(() => _paletteChoice = choice),
                onLock: () => setState(() => _unlocked = false),
              ),
    );
  }
}

class _AuthLoadingScreen extends StatelessWidget {
  const _AuthLoadingScreen();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _GoogleWelcomeScreen extends StatelessWidget {
  const _GoogleWelcomeScreen({
    required this.busy,
    required this.error,
    required this.onSignIn,
  });

  final bool busy;
  final String? error;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) => _AuthFrame(
    icon: Icons.cloud_outlined,
    title: 'Saját tér. Minden eszközödön.',
    subtitle: 'Jelentkezz be Google-fiókkal a Drive-tárhelyedhez.',
    error: error,
    child: FilledButton.icon(
      onPressed: busy ? null : onSignIn,
      icon:
          busy
              ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
              : const Icon(Icons.login_rounded),
      label: Text(busy ? 'Kapcsolódás…' : 'Folytatás Google-fiókkal'),
    ),
  );
}

class _PinSetupScreen extends StatefulWidget {
  const _PinSetupScreen({
    required this.busy,
    required this.error,
    required this.existing,
    required this.onCreatePin,
  });

  final bool busy;
  final String? error;
  final bool existing;
  final ValueChanged<String> onCreatePin;

  @override
  State<_PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<_PinSetupScreen> {
  final _pin = TextEditingController();
  final _confirmation = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _pin.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pin.text;
    if (pin.length < 6 || !RegExp(r'^\d+$').hasMatch(pin)) {
      setState(() => _validationError = 'A PIN legalább 6 számjegyből álljon.');
      return;
    }
    if (!widget.existing && pin != _confirmation.text) {
      setState(() => _validationError = 'A két PIN nem egyezik.');
      return;
    }
    setState(() => _validationError = null);
    widget.onCreatePin(pin);
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
    icon: Icons.lock_outline_rounded,
    title:
        widget.existing ? 'Add meg a közös PIN-t' : 'Hozz létre egy PIN-kódot',
    subtitle:
        widget.existing
            ? 'Ez a PIN minden D-eszközön azonos.'
            : 'Ezt a PIN-t használod majd minden eszközödön.',
    error: _validationError ?? widget.error,
    child: Column(
      children: [
        _PinField(
          controller: _pin,
          label: 'PIN-kód',
          onSubmitted: widget.existing ? (_) => _submit() : null,
        ),
        if (!widget.existing) ...[
          const SizedBox(height: 12),
          _PinField(
            controller: _confirmation,
            label: 'PIN-kód újra',
            onSubmitted: (_) => _submit(),
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: widget.busy ? null : _submit,
            child:
                widget.busy
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : Text(widget.existing ? 'Feloldás' : 'PIN beállítása'),
          ),
        ),
      ],
    ),
  );
}

class _PinUnlockScreen extends StatefulWidget {
  const _PinUnlockScreen({
    required this.busy,
    required this.error,
    required this.onUnlock,
    required this.onResetProfile,
    required this.onResetSharedPin,
  });

  final bool busy;
  final String? error;
  final ValueChanged<String> onUnlock;
  final VoidCallback onResetProfile;
  final VoidCallback onResetSharedPin;

  @override
  State<_PinUnlockScreen> createState() => _PinUnlockScreenState();
}

class _PinUnlockScreenState extends State<_PinUnlockScreen> {
  final _pin = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _confirmReset({required bool resetSharedPin}) async {
    final shouldReset = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(
              resetSharedPin ? 'Közös PIN visszaállítása?' : 'Újracsatlakozás?',
            ),
            content: const Text(
              'Törlődik az eszköz mentett bejelentkezése, és újra Google-lel '
              'kell csatlakoznod. A Drive-fájljaid és a D_profile mappa '
              'megmaradnak. A közös PIN visszaállítása minden eszközön '
              'újracsatlakozást igényel.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Mégse'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  resetSharedPin ? 'PIN visszaállítása' : 'Újracsatlakozás',
                ),
              ),
            ],
          ),
    );
    if (shouldReset == true) {
      if (resetSharedPin) {
        widget.onResetSharedPin();
      } else {
        widget.onResetProfile();
      }
    }
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
    icon: Icons.lock_rounded,
    title: 'Üdv újra',
    subtitle: 'Add meg a PIN-kódod a feloldáshoz.',
    error: widget.error,
    child: Column(
      children: [
        _PinField(
          controller: _pin,
          label: 'PIN-kód',
          onSubmitted: (_) => widget.onUnlock(_pin.text),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: widget.busy ? null : () => widget.onUnlock(_pin.text),
            child:
                widget.busy
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Text('Feloldás'),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed:
              widget.busy ? null : () => _confirmReset(resetSharedPin: false),
          child: const Text('PIN elfelejtve vagy megváltozott?'),
        ),
        TextButton(
          onPressed:
              widget.busy ? null : () => _confirmReset(resetSharedPin: true),
          child: const Text('Elfelejtettem a közös PIN-t'),
        ),
      ],
    ),
  );
}

class _PinField extends StatelessWidget {
  const _PinField({
    required this.controller,
    required this.label,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: true,
    obscureText: true,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.done,
    maxLength: 12,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      labelText: label,
      counterText: '',
      prefixIcon: const Icon(Icons.pin_outlined),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

class _AuthFrame extends StatelessWidget {
  const _AuthFrame({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.error,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Theme.of(context).scaffoldBackgroundColor, scheme.surface],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: scheme.outlineVariant),
                  boxShadow: [
                    BoxShadow(
                      color: scheme.onSurface.withValues(alpha: .07),
                      blurRadius: 40,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: Icon(icon, color: scheme.primary, size: 28),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      if (error != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            error!,
                            style: TextStyle(color: scheme.onErrorContainer),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      child,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _ShellApp { files, settings, editor, todos }

enum _ShortcutAction {
  launcher,
  close,
  minimize,
  maximize,
  switchWindow,
  lock,
  save,
  refreshFiles,
  newText,
}

extension on _ShortcutAction {
  String get label => switch (this) {
    _ShortcutAction.launcher => 'Alkalmazásindító',
    _ShortcutAction.close => 'Ablak bezárása',
    _ShortcutAction.minimize => 'Ablak minimalizálása',
    _ShortcutAction.maximize => 'Ablak teljes méretre',
    _ShortcutAction.switchWindow => 'Ablakváltás',
    _ShortcutAction.lock => 'D zárolása',
    _ShortcutAction.save => 'Aktív szöveg mentése',
    _ShortcutAction.refreshFiles => 'Fájlok frissítése',
    _ShortcutAction.newText => 'Új szövegfájl',
  };

  String get id => name;

  String get category => switch (this) {
    _ShortcutAction.launcher ||
    _ShortcutAction.close ||
    _ShortcutAction.minimize ||
    _ShortcutAction.maximize ||
    _ShortcutAction.switchWindow ||
    _ShortcutAction.lock => 'Rendszer',
    _ShortcutAction.refreshFiles || _ShortcutAction.newText => 'Fájlok',
    _ShortcutAction.save => 'Szerkesztő',
  };
}

const _defaultShortcutBindings = <_ShortcutAction, String>{
  _ShortcutAction.launcher: 'super+space',
  _ShortcutAction.close: 'super+q',
  _ShortcutAction.minimize: 'super+down',
  _ShortcutAction.maximize: 'super+up',
  _ShortcutAction.switchWindow: 'super+tab',
  _ShortcutAction.lock: 'super+l',
  _ShortcutAction.save: 'super+s',
  _ShortcutAction.refreshFiles: 'super+r',
  _ShortcutAction.newText: 'super+n',
};

const _superModifierNames = <String, String>{
  'meta': 'Meta',
  'ctrl': 'Ctrl',
  'alt': 'Alt',
  'shift': 'Shift',
};

const _shortcutKeys = <String, LogicalKeyboardKey>{
  'space': LogicalKeyboardKey.space,
  'comma': LogicalKeyboardKey.comma,
  'period': LogicalKeyboardKey.period,
  'minus': LogicalKeyboardKey.minus,
  'equal': LogicalKeyboardKey.equal,
  'bracketleft': LogicalKeyboardKey.bracketLeft,
  'bracketright': LogicalKeyboardKey.bracketRight,
  'backslash': LogicalKeyboardKey.backslash,
  'semicolon': LogicalKeyboardKey.semicolon,
  'quote': LogicalKeyboardKey.quote,
  'backquote': LogicalKeyboardKey.backquote,
  'slash': LogicalKeyboardKey.slash,
  'tab': LogicalKeyboardKey.tab,
  'enter': LogicalKeyboardKey.enter,
  'escape': LogicalKeyboardKey.escape,
  'backspace': LogicalKeyboardKey.backspace,
  'delete': LogicalKeyboardKey.delete,
  'home': LogicalKeyboardKey.home,
  'end': LogicalKeyboardKey.end,
  'insert': LogicalKeyboardKey.insert,
  'pageup': LogicalKeyboardKey.pageUp,
  'pagedown': LogicalKeyboardKey.pageDown,
  'capslock': LogicalKeyboardKey.capsLock,
  'up': LogicalKeyboardKey.arrowUp,
  'down': LogicalKeyboardKey.arrowDown,
  'left': LogicalKeyboardKey.arrowLeft,
  'right': LogicalKeyboardKey.arrowRight,
  'f1': LogicalKeyboardKey.f1,
  'f2': LogicalKeyboardKey.f2,
  'f3': LogicalKeyboardKey.f3,
  'f4': LogicalKeyboardKey.f4,
  'f5': LogicalKeyboardKey.f5,
  'f6': LogicalKeyboardKey.f6,
  'f7': LogicalKeyboardKey.f7,
  'f8': LogicalKeyboardKey.f8,
  'f9': LogicalKeyboardKey.f9,
  'f10': LogicalKeyboardKey.f10,
  'f11': LogicalKeyboardKey.f11,
  'f12': LogicalKeyboardKey.f12,
  'a': LogicalKeyboardKey.keyA,
  'b': LogicalKeyboardKey.keyB,
  'c': LogicalKeyboardKey.keyC,
  'd': LogicalKeyboardKey.keyD,
  'e': LogicalKeyboardKey.keyE,
  'f': LogicalKeyboardKey.keyF,
  'g': LogicalKeyboardKey.keyG,
  'h': LogicalKeyboardKey.keyH,
  'i': LogicalKeyboardKey.keyI,
  'j': LogicalKeyboardKey.keyJ,
  'k': LogicalKeyboardKey.keyK,
  'l': LogicalKeyboardKey.keyL,
  'm': LogicalKeyboardKey.keyM,
  'n': LogicalKeyboardKey.keyN,
  'o': LogicalKeyboardKey.keyO,
  'p': LogicalKeyboardKey.keyP,
  'q': LogicalKeyboardKey.keyQ,
  'r': LogicalKeyboardKey.keyR,
  's': LogicalKeyboardKey.keyS,
  't': LogicalKeyboardKey.keyT,
  'u': LogicalKeyboardKey.keyU,
  'v': LogicalKeyboardKey.keyV,
  'w': LogicalKeyboardKey.keyW,
  'x': LogicalKeyboardKey.keyX,
  'y': LogicalKeyboardKey.keyY,
  'z': LogicalKeyboardKey.keyZ,
  '0': LogicalKeyboardKey.digit0,
  '1': LogicalKeyboardKey.digit1,
  '2': LogicalKeyboardKey.digit2,
  '3': LogicalKeyboardKey.digit3,
  '4': LogicalKeyboardKey.digit4,
  '5': LogicalKeyboardKey.digit5,
  '6': LogicalKeyboardKey.digit6,
  '7': LogicalKeyboardKey.digit7,
  '8': LogicalKeyboardKey.digit8,
  '9': LogicalKeyboardKey.digit9,
};

ShortcutActivator _shortcutActivator(
  String binding, {
  String superKey = 'meta',
}) {
  final parts = binding.split('+');
  if (parts.length < 2) {
    throw ArgumentError.value(
      binding,
      'binding',
      'A shortcut needs a modifier',
    );
  }
  final keyName = parts.last;
  final key = _shortcutKeys[keyName];
  if (key == null) {
    throw ArgumentError.value(binding, 'binding', 'Unsupported shortcut');
  }
  final superIsActive = parts.contains('super');
  return SingleActivator(
    key,
    control: parts.contains('ctrl') || (superIsActive && superKey == 'ctrl'),
    shift: parts.contains('shift') || (superIsActive && superKey == 'shift'),
    alt: parts.contains('alt') || (superIsActive && superKey == 'alt'),
    meta: parts.contains('meta') || (superIsActive && superKey == 'meta'),
  );
}

String _shortcutSignature(String binding, String superKey) {
  final parts = binding.split('+');
  final modifiers =
      parts
          .take(parts.length - 1)
          .map((modifier) => modifier == 'super' ? superKey : modifier)
          .toSet()
          .toList()
        ..sort();
  return [...modifiers, parts.last].join('+');
}

class _OSWindow {
  _OSWindow({
    required this.id,
    required this.app,
    required Offset position,
    required Size size,
    this.file,
    this.parentId,
    this.name = '',
    this.content = '',
    this.isNew = false,
    this.workspace = false,
  }) : _position = position,
       _size = size {
    layoutRevision = ValueNotifier(0);
  }

  final int id;
  final _ShellApp app;
  late final ValueNotifier<int> layoutRevision;
  Offset _position;
  Size _size;
  Offset get position => _position;
  set position(Offset value) {
    _position = value;
    layoutRevision.value++;
  }

  Size get size => _size;
  set size(Size value) {
    _size = value;
    layoutRevision.value++;
  }

  void dispose() => layoutRevision.dispose();
  WorkspaceFile? file;
  String? parentId;
  String name;
  String content;
  bool isNew;
  final bool workspace;
  bool dirty = false;
  bool maximized = false;
  bool minimized = false;

  String get title => switch (app) {
    _ShellApp.files => 'Fájlok',
    _ShellApp.settings => 'Beállítások',
    _ShellApp.editor => name.isEmpty ? 'Új szöveg.txt' : name,
    _ShellApp.todos => 'TODO',
  };

  IconData get icon => switch (app) {
    _ShellApp.files => Icons.folder_copy_rounded,
    _ShellApp.settings => Icons.tune_rounded,
    _ShellApp.editor => Icons.edit_note_rounded,
    _ShellApp.todos => Icons.task_alt_rounded,
  };
}

class _OSNotice {
  _OSNotice(this.id, this.message);

  final int id;
  final String message;
}

class _FolderCrumb {
  const _FolderCrumb(this.id, this.name);

  final String id;
  final String name;
}

Map<String, dynamic> _fileProfileRecord(WorkspaceFile file, String? parentId) =>
    {
      'id': file.id,
      'name': file.name,
      'mimeType': file.mimeType,
      'modified': file.modified.toUtc().toIso8601String(),
      if (parentId != null) 'parentId': parentId,
    };

WorkspaceFile? _fileFromProfileRecord(Object? value) {
  if (value is! Map<String, dynamic> ||
      value['id'] is! String ||
      value['name'] is! String ||
      value['mimeType'] is! String) {
    return null;
  }
  return WorkspaceFile(
    id: value['id'] as String,
    name: value['name'] as String,
    mimeType: value['mimeType'] as String,
    modified:
        DateTime.tryParse(value['modified'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

class DDesktopShell extends StatefulWidget {
  const DDesktopShell({
    required this.storage,
    required this.cloudProfile,
    required this.palette,
    required this.paletteChoice,
    required this.onPaletteChanged,
    required this.onLock,
    super.key,
  });

  final WorkspaceStorage storage;
  final Map<String, dynamic> cloudProfile;
  final DPalette palette;
  final PaletteChoice paletteChoice;
  final ValueChanged<PaletteChoice> onPaletteChanged;
  final VoidCallback onLock;

  @override
  State<DDesktopShell> createState() => _DDesktopShellState();
}

class _DDesktopShellState extends State<DDesktopShell> with WindowListener {
  final _windows = <_OSWindow>[];
  final _crumbs = <_FolderCrumb>[];
  final _files = <WorkspaceFile>[];
  final _searchController = TextEditingController();
  final _fileSearchFocus = FocusNode();
  final _settingsSearchController = TextEditingController();
  final _settingsSearchFocus = FocusNode();
  final _recentFiles = <WorkspaceFile>[];
  final _favoriteFiles = <WorkspaceFile>[];
  final _fileParents = <String, String>{};
  final _notices = <_OSNotice>[];
  final _noticeTimers = <int, Timer>{};
  final _launcherSearch = TextEditingController();
  final _launcherFocus = FocusNode();
  final _todos = <WorkspaceTodo>[];
  WorkspaceLocation? _location;
  String? _currentFolderId;
  bool _loading = false;
  bool _busy = false;
  String? _activity;
  double? _activityProgress;
  String? _error;
  String _search = '';
  String _settingsSearch = '';
  int _nextWindowId = 0;
  int _nextNoticeId = 0;
  int _settingsPage = 0;
  Map<String, dynamic> _profileSettings = {};
  bool _loadingProfile = false;
  bool _launcherVisible = false;
  bool _mobileLauncherDragFromTop = false;
  double _mobileLauncherDragDistance = 0;
  String _fileTab = 'all';
  int? _draggingWindowId;
  Future<void> _profileSaveQueue = Future<void>.value();
  Uint8List? _wallpaperBytes;
  Completer<void>? _uploadsSettled;
  String? _uploadFailure;
  bool _allowSystemPop = false;
  Future<void>? _exitRequest;

  @override
  void initState() {
    super.initState();
    _profileSettings = Map<String, dynamic>.from(widget.cloudProfile);
    _todos.addAll(_profileTodos(_profileSettings['todos']));
    _recentFiles.addAll(_profileFiles(_profileSettings['recentFiles']));
    _favoriteFiles.addAll(_profileFiles(_profileSettings['favoriteFiles']));
    for (final item in [..._recentFiles, ..._favoriteFiles]) {
      final record = _recordForFile(_profileSettings, item.id);
      final parentId = record?['parentId'];
      if (parentId is String) _fileParents[item.id] = parentId;
    }
    TodoReminderService.instance.error.addListener(_onReminderError);
    _onReminderError();
    _restoreDrive();
    if (Platform.isLinux && !const bool.fromEnvironment('FLUTTER_TEST')) {
      windowManager.addListener(this);
      unawaited(_configureDesktopClose());
    }
  }

  Future<void> _configureDesktopClose() async {
    try {
      await windowManager.ensureInitialized();
      await windowManager.setPreventClose(true);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Nem sikerült a biztonságos bezárás: $error');
      }
    }
  }

  @override
  void onWindowClose() {
    unawaited(_requestApplicationClose());
  }

  Future<bool> _prepareForExit() async {
    for (final window in _windows.where((item) => item.dirty).toList()) {
      if (!mounted) return false;
      final choice = await showDialog<String>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Nem mentett módosítások'),
              content: Text('Mented a(z) ${window.name} fájlt bezárás előtt?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, 'cancel'),
                  child: const Text('Mégse'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, 'discard'),
                  child: const Text('Elvetés'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, 'save'),
                  child: const Text('Mentés'),
                ),
              ],
            ),
      );
      if (!mounted) return false;
      if (choice == null || choice == 'cancel') return false;
      if (choice == 'save' && !await _saveEditor(window)) return false;
      if (choice == 'discard') window.dirty = false;
    }
    if (mounted) {
      setState(() {
        _activity = 'Feltöltések befejezése';
        _activityProgress = null;
      });
    }
    final saved = await _waitForCloudWrites();
    if (mounted) {
      setState(() {
        _activity = null;
        _activityProgress = null;
      });
    }
    return saved;
  }

  Future<void> _requestApplicationClose() {
    final pending = _exitRequest;
    if (pending != null) return pending;
    final request = () async {
      try {
        if (!await _prepareForExit()) return;
        await windowManager.setPreventClose(false);
        await windowManager.destroy();
      } catch (error) {
        if (mounted) {
          setState(() => _error = 'Nem sikerült biztonságosan bezárni: $error');
        }
      }
    }();
    _exitRequest = request.whenComplete(() => _exitRequest = null);
    return _exitRequest!;
  }

  Future<void> _requestSystemPop() async {
    if (_exitRequest != null) return;
    final request = _prepareForExit();
    _exitRequest = request
        .then((ready) async {
          if (!ready || !mounted) return;
          setState(() => _allowSystemPop = true);
          await WidgetsBinding.instance.endOfFrame;
          if (mounted) await Navigator.of(context).maybePop();
        })
        .whenComplete(() => _exitRequest = null);
    await _exitRequest;
  }

  @override
  void dispose() {
    if (Platform.isLinux && !const bool.fromEnvironment('FLUTTER_TEST')) {
      windowManager.removeListener(this);
    }
    _searchController.dispose();
    _launcherSearch.dispose();
    _launcherFocus.dispose();
    _fileSearchFocus.dispose();
    _settingsSearchController.dispose();
    _settingsSearchFocus.dispose();
    for (final timer in _noticeTimers.values) {
      timer.cancel();
    }
    for (final window in _windows) {
      window.dispose();
    }
    TodoReminderService.instance.error.removeListener(_onReminderError);
    super.dispose();
  }

  void _onReminderError() {
    final error = TodoReminderService.instance.error.value;
    if (!mounted || error == null) return;
    setState(() => _error = 'TODO-emlékeztető hiba: ${_errorMessage(error)}');
  }

  Future<void> _restoreDrive() async {
    try {
      final location = await widget.storage.restoreLocation();
      if (location == null) return;
      final files = await widget.storage.listFiles(location);
      if (!mounted) return;
      setState(() {
        _location = location;
        _currentFolderId = location.value;
        _crumbs
          ..clear()
          ..add(_FolderCrumb(location.value, 'D'));
        _files
          ..clear()
          ..addAll(files);
        for (final file in files) {
          _fileParents[file.id] = location.value;
        }
      });
      final wallpaperId = _profileSettings['wallpaperImageFileId'];
      if (wallpaperId is String && wallpaperId.isNotEmpty) {
        final bytes = await widget.storage.downloadFile(
          WorkspaceFile(
            id: wallpaperId,
            name: 'wallpaper',
            modified: DateTime.fromMillisecondsSinceEpoch(0),
            mimeType: 'image/*',
          ),
        );
        if (mounted) {
          setState(() => _wallpaperBytes = Uint8List.fromList(bytes));
        }
      }
      final remindersReady = await TodoReminderService.instance.synchronize(
        _todos,
      );
      if (!remindersReady && mounted) {
        setState(
          () => _error = 'Engedélyezd az értesítéseket a TODO-emlékeztetőkhöz.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    }
  }

  Future<void> _saveTheme(PaletteChoice choice) async {
    widget.onPaletteChanged(choice);
    try {
      await widget.storage.saveCachedTheme(choice.name);
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    }
    final location = _location;
    if (location == null) return;
    setState(() {
      _profileSettings = Map<String, dynamic>.from(_profileSettings)
        ..['theme'] = choice.name;
    });
    await _persistProfile();
  }

  Future<bool> _setShortcut(_ShortcutAction action, String binding) async {
    final current = _shortcutBindings();
    if (current.entries.any(
      (entry) =>
          entry.key != action &&
          _shortcutSignature(entry.value, _superKey) ==
              _shortcutSignature(binding, _superKey),
    )) {
      _notify('Ezt a billentyűparancsot már használja egy másik művelet.');
      return false;
    }
    final saved = Map<String, String>.from(
      _profileSettings['shortcuts'] is Map
          ? (_profileSettings['shortcuts'] as Map).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          )
          : const <String, String>{},
    )..[action.id] = binding;
    setState(() {
      _profileSettings = Map<String, dynamic>.from(_profileSettings)
        ..['shortcuts'] = saved;
    });
    await _persistProfile();
    return true;
  }

  String get _superKey {
    final value = _profileSettings['superKey'];
    return _superModifierNames.containsKey(value) ? value as String : 'meta';
  }

  Future<void> _setSuperKey(String value) async {
    if (!_superModifierNames.containsKey(value)) {
      throw ArgumentError.value(value, 'value', 'Unsupported Super modifier');
    }
    final signatures = <String>{};
    for (final binding in _shortcutBindings().values) {
      if (!signatures.add(_shortcutSignature(binding, value))) {
        _notify('Ezzel a Super-billentyűvel két billentyűparancs ütközne.');
        return;
      }
    }
    setState(() {
      _profileSettings = Map<String, dynamic>.from(_profileSettings)
        ..['superKey'] = value;
    });
    await _persistProfile();
  }

  Map<_ShortcutAction, String> _shortcutBindings() {
    final configured = _profileSettings['shortcuts'];
    return {
      for (final action in _ShortcutAction.values)
        action:
            configured is Map &&
                    configured[action.id] is String &&
                    _isValidShortcut(configured[action.id] as String)
                ? (action == _ShortcutAction.launcher &&
                        configured[action.id] == 'super'
                    ? 'super+space'
                    : configured[action.id] as String)
                : _defaultShortcutBindings[action]!,
    };
  }

  bool _isValidShortcut(String binding) {
    if (binding == 'super') return true;
    try {
      _shortcutActivator(binding, superKey: _superKey);
      return true;
    } on ArgumentError {
      return false;
    }
  }

  List<WorkspaceTodo> _profileTodos(Object? value) =>
      value is List
          ? value
              .map(WorkspaceTodo.fromJson)
              .whereType<WorkspaceTodo>()
              .toList()
          : <WorkspaceTodo>[];

  List<WorkspaceFile> _profileFiles(Object? value) =>
      value is List
          ? value
              .map(_fileFromProfileRecord)
              .whereType<WorkspaceFile>()
              .toList()
          : <WorkspaceFile>[];

  Map<String, dynamic>? _recordForFile(
    Map<String, dynamic> profile,
    String id,
  ) {
    for (final key in ['recentFiles', 'favoriteFiles']) {
      final entries = profile[key];
      if (entries is! List) continue;
      for (final entry in entries) {
        if (entry is Map<String, dynamic> && entry['id'] == id) return entry;
      }
    }
    return null;
  }

  Future<void> _persistProfile() async {
    final location = _location;
    if (location == null) return;
    final previous = _profileSaveQueue.catchError((Object _) {});
    final next = previous.then((_) async {
      final profile = Map<String, dynamic>.from(_profileSettings);
      final appData = <String, dynamic>{
        'recentFiles':
            _recentFiles
                .map((file) => _fileProfileRecord(file, _fileParents[file.id]))
                .toList(),
        'favoriteFiles':
            _favoriteFiles
                .map((file) => _fileProfileRecord(file, _fileParents[file.id]))
                .toList(),
        'todos': _todos.map((task) => task.toJson()).toList(),
        if (profile['wallpaperImageFileId'] is String)
          'wallpaperImageFileId': profile['wallpaperImageFileId'],
      };
      for (final key in [
        'recentFiles',
        'favoriteFiles',
        'todos',
        'wallpaperImageFileId',
      ]) {
        profile.remove(key);
      }
      await widget.storage.saveAppData(location, appData);
      await widget.storage.saveProfile(location, profile);
      if (mounted) {
        setState(() => _profileSettings = {...profile, ...appData});
      }
    });
    _profileSaveQueue = next;
    try {
      await next;
    } catch (error) {
      _uploadFailure = _errorMessage(error);
      if (mounted) setState(() => _error = _errorMessage(error));
    }
  }

  void _rememberFile(WorkspaceFile file) {
    final parentId = _fileParents[file.id] ?? _currentFolderId;
    if (parentId != null) _fileParents[file.id] = parentId;
    setState(() {
      _recentFiles
        ..removeWhere((item) => item.id == file.id)
        ..insert(0, file);
      if (_recentFiles.length > 30) {
        _recentFiles.removeRange(30, _recentFiles.length);
      }
    });
    unawaited(_persistProfile());
  }

  void _toggleFavorite(WorkspaceFile file) {
    final parentId = _fileParents[file.id] ?? _currentFolderId;
    if (parentId != null) _fileParents[file.id] = parentId;
    setState(() {
      if (_favoriteFiles.any((item) => item.id == file.id)) {
        _favoriteFiles.removeWhere((item) => item.id == file.id);
      } else {
        _favoriteFiles.insert(0, file);
      }
    });
    unawaited(_persistProfile());
  }

  Future<void> _changeSharedPin(String currentPin, String newPin) async {
    final location = _location;
    if (location == null) {
      setState(() => _error = 'Nincs Google Drive-kapcsolat.');
      return;
    }
    setState(() {
      _busy = true;
      _activity = 'Közös PIN frissítése';
      _error = null;
    });
    try {
      await widget.storage.changeSharedPin(
        location,
        currentPin: currentPin,
        newPin: newPin,
      );
      if (mounted) {
        _notify(
          'A közös PIN megváltozott. Más eszközök újracsatlakozást kérhetnek.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
          _activityProgress = null;
        });
      }
    }
  }

  Future<void> _selectProfileImage() async {
    final location = _location;
    if (location == null) return;
    if (mounted) {
      setState(() {
        _loadingProfile = true;
        _busy = true;
        _activity = 'Profilkép feltöltése';
        _uploadFailure = null;
      });
    }
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Profilkép kiválasztása',
        type: FileType.image,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final uploaded = await widget.storage.uploadProfileImage(
        location,
        name: file.name,
        bytes: bytes,
      );
      setState(() {
        _profileSettings = Map<String, dynamic>.from(_profileSettings)
          ..['profileImageFileId'] = uploaded.id;
      });
      await _persistProfile();
    } catch (error) {
      _uploadFailure = _errorMessage(error);
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _loadingProfile = false;
          _busy = false;
          _activity = null;
        });
      }
    }
  }

  Future<void> _selectWallpaper() async {
    final location = _location;
    if (location == null) {
      _notify('Csatlakoztasd a Google Drive-ot a háttérkép mentéséhez.');
      return;
    }
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Háttérkép kiválasztása',
        type: FileType.image,
      );
      if (file == null) return;
      setState(() {
        _busy = true;
        _activity = 'Háttérkép feltöltése';
        _error = null;
        _uploadFailure = null;
      });
      final bytes = await file.readAsBytes();
      final uploaded = await widget.storage.uploadAppDataFile(
        location,
        name: file.name,
        bytes: bytes,
      );
      _profileSettings = Map<String, dynamic>.from(_profileSettings)
        ..['wallpaperImageFileId'] = uploaded.id;
      await _persistProfile();
      if (mounted) {
        setState(() => _wallpaperBytes = Uint8List.fromList(bytes));
        _notify('Háttérkép beállítva.');
      }
    } catch (error) {
      _uploadFailure = _errorMessage(error);
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
        });
      }
    }
  }

  Future<void> _resetWallpaper() async {
    _profileSettings = Map<String, dynamic>.from(_profileSettings)
      ..remove('wallpaperImageFileId');
    if (mounted) setState(() => _wallpaperBytes = null);
    await _persistProfile();
  }

  Future<List<int>> _downloadProfileImage(String fileId) =>
      widget.storage.downloadFile(
        WorkspaceFile(
          id: fileId,
          name: 'profile-image',
          modified: DateTime.fromMillisecondsSinceEpoch(0),
          mimeType: 'image/*',
        ),
      );

  Future<void> _resetProfileImage() async {
    final location = _location;
    if (location == null) return;
    setState(() {
      _profileSettings =
          Map<String, dynamic>.from(_profileSettings)
            ..['profileImageFileId'] = null
            ..['profileImageUrl'] = widget.storage.signedInIdentity['picture'];
    });
    try {
      await _persistProfile();
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    }
  }

  String _errorMessage(Object error) {
    if (error is WorkspaceStorageException) return error.message;
    if (error is FileSystemException) return error.message;
    return error.toString();
  }

  void _notify(String message) {
    final id = _nextNoticeId++;
    if (_notices.length >= 4) {
      final removed = _notices.removeAt(0);
      _noticeTimers.remove(removed.id)?.cancel();
    }
    setState(() => _notices.add(_OSNotice(id, message)));
    _noticeTimers[id] = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _notices.removeWhere((notice) => notice.id == id));
      _noticeTimers.remove(id);
    });
  }

  Future<void> _ensureDrive() async {
    if (_location != null) return;
    setState(() {
      _busy = true;
      _activity = 'Google Drive csatlakoztatása';
      _error = null;
    });
    try {
      final location = await widget.storage.chooseLocation();
      if (location == null) return;
      await widget.storage.saveLocation(location);
      final files = await widget.storage.listFiles(location);
      if (!mounted) return;
      setState(() {
        _location = location;
        _currentFolderId = location.value;
        _crumbs
          ..clear()
          ..add(_FolderCrumb(location.value, 'D'));
        _files
          ..clear()
          ..addAll(files);
        for (final file in files) {
          _fileParents[file.id] = location.value;
        }
      });
      _notify('A Drive csatlakoztatva.');
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
        });
      }
    }
  }

  Future<void> _refreshFiles() async {
    final location = _location;
    final parentId = _currentFolderId;
    if (location == null || parentId == null) return;
    setState(() {
      _loading = true;
      _activity = 'Fájlok frissítése';
      _activityProgress = null;
      _error = null;
    });
    try {
      final files = await widget.storage.listFiles(
        location,
        parentId: parentId,
      );
      if (!mounted) return;
      setState(() {
        _files
          ..clear()
          ..addAll(files);
        for (final file in files) {
          _fileParents[file.id] = parentId;
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _activity = null;
        });
      }
    }
  }

  void _launch(_ShellApp app) {
    final existing = _windows.where((window) => window.app == app).firstOrNull;
    if (existing != null) {
      setState(() {
        existing.minimized = false;
        _windows
          ..remove(existing)
          ..add(existing);
      });
      if (app == _ShellApp.files && _location == null) _ensureDrive();
      return;
    }
    final index = _windows.length;
    final window = _OSWindow(
      id: _nextWindowId++,
      app: app,
      position: Offset(90 + index * 30, 55 + index * 26),
      size: const Size(860, 590),
    );
    setState(() => _windows.add(window));
    if (app == _ShellApp.files && _location == null) _ensureDrive();
  }

  Future<void> _launchStandaloneEditor() async {
    if (_location == null) await _ensureDrive();
    final parentId = _currentFolderId;
    if (parentId == null) return;
    final lastId = _profileSettings['lastEditedFileId'];
    final candidates = [
      ..._recentFiles,
      ..._favoriteFiles,
      ..._files.where((file) => !file.isFolder && file.isText),
    ];
    final lastFile = candidates.where((file) => file.id == lastId).firstOrNull;
    final fallbackFile =
        lastFile ??
        candidates.where((file) => !file.isFolder && file.isText).firstOrNull;
    if (fallbackFile != null) {
      await _openFile(fallbackFile);
      return;
    }
    _launchEditor(
      name: 'Új szöveg.txt',
      content: '',
      parentId: parentId,
      isNew: true,
    );
  }

  void _launchEditor({
    required String name,
    required String content,
    required String parentId,
    WorkspaceFile? file,
    bool isNew = false,
    bool workspace = false,
  }) {
    if (file != null) {
      final existing =
          _windows
              .where(
                (window) =>
                    window.app == _ShellApp.editor &&
                    window.file?.id == file.id,
              )
              .firstOrNull;
      if (existing != null) {
        setState(() {
          existing.minimized = false;
          _windows
            ..remove(existing)
            ..add(existing);
        });
        return;
      }
    }
    final index = _windows.length;
    setState(() {
      _windows.add(
        _OSWindow(
          id: _nextWindowId++,
          app: _ShellApp.editor,
          position: Offset(120 + index * 24, 72 + index * 20),
          size: const Size(820, 600),
          file: file,
          parentId: parentId,
          name: name,
          content: content,
          isNew: isNew,
          workspace: workspace,
        ),
      );
    });
    if (file != null) {
      _profileSettings = Map<String, dynamic>.from(_profileSettings)
        ..['lastEditedFileId'] = file.id;
      unawaited(_persistProfile());
    }
  }

  Future<void> _saveTodos(List<WorkspaceTodo> tasks) async {
    if (_location == null) {
      setState(() => _error = 'Csatlakoztasd a Google Drive-ot a mentéshez.');
      return;
    }
    setState(() {
      _todos
        ..clear()
        ..addAll(tasks);
      _profileSettings = Map<String, dynamic>.from(_profileSettings)
        ..['todos'] = _todos.map((task) => task.toJson()).toList();
    });
    await _persistProfile();
    try {
      final permitted = await TodoReminderService.instance.synchronize(_todos);
      if (!permitted && mounted) {
        setState(
          () => _error = 'Engedélyezd az értesítéseket a TODO-emlékeztetőkhöz.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    }
  }

  Future<void> _quickAddTodo() async {
    _closeLauncher();
    _launch(_ShellApp.todos);
    final task = await showDialog<WorkspaceTodo>(
      context: context,
      builder: (context) => const TodoEditDialog(),
    );
    if (task == null) return;
    await _saveTodos([..._todos, task]);
  }

  void _openLauncher({bool focus = true}) {
    setState(() {
      _launcherVisible = true;
      _launcherSearch.clear();
    });
    if (focus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _launcherFocus.requestFocus();
      });
    }
  }

  void _closeLauncher() {
    if (!_launcherVisible) return;
    setState(() => _launcherVisible = false);
    _launcherFocus.unfocus();
  }

  void _launchFromLauncher(_ShellApp app) {
    _closeLauncher();
    if (app == _ShellApp.editor) {
      unawaited(_launchStandaloneEditor());
    } else {
      _launch(app);
    }
  }

  void _lockFromLauncher() {
    _closeLauncher();
    widget.onLock();
  }

  Future<void> _openFile(WorkspaceFile file) async {
    if (file.isFolder) {
      final location = _location;
      if (location == null) return;
      _rememberFile(file);
      setState(() {
        _currentFolderId = file.id;
        if (_fileTab == 'all') {
          _crumbs.add(_FolderCrumb(file.id, file.name));
        } else {
          _crumbs
            ..clear()
            ..add(_FolderCrumb(location.value, 'D'))
            ..add(_FolderCrumb(file.id, file.name));
          _fileTab = 'all';
        }
        _search = '';
        _searchController.clear();
        _loading = true;
      });
      await _refreshFiles();
      return;
    }
    if (!file.isText) {
      _rememberFile(file);
      await _downloadFile(file);
      return;
    }
    final location = _location;
    if (location == null) return;
    setState(() {
      _busy = true;
      _activity = file.isText ? 'Szöveg megnyitása' : 'Fájl letöltése';
    });
    try {
      final content = await widget.storage.readTextFile(location, file);
      if (!mounted) return;
      final parentId =
          _fileParents[file.id] ?? _currentFolderId ?? location.value;
      _rememberFile(file);
      _launchEditor(
        name: file.name,
        content: content,
        parentId: parentId,
        file: file,
      );
    } on WorkspaceBinaryFileException {
      if (mounted) await _downloadFile(file);
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
          _activityProgress = null;
        });
      }
    }
  }

  Future<void> _openFolderInEditor(WorkspaceFile folder) async {
    if (!folder.isFolder) return;
    final location = _location;
    if (location == null) return;
    _rememberFile(folder);
    setState(() {
      _currentFolderId = folder.id;
      _crumbs
        ..clear()
        ..add(_FolderCrumb(location.value, 'D'))
        ..add(_FolderCrumb(folder.id, folder.name));
      _fileTab = 'all';
      _search = '';
      _searchController.clear();
    });
    await _refreshFiles();
    if (!mounted) return;
    _launchEditor(
      name: 'Új szöveg.txt',
      content: '',
      parentId: folder.id,
      isNew: true,
      workspace: true,
    );
  }

  void _openNewText() {
    final parentId = _currentFolderId;
    if (parentId == null) return;
    _launchEditor(
      name: 'Új szöveg.txt',
      content: '',
      parentId: parentId,
      isNew: true,
    );
  }

  Future<bool> _saveEditor(_OSWindow window) async {
    final location = _location;
    if (location == null) {
      setState(() => _error = 'Nincs Google Drive-kapcsolat.');
      return false;
    }
    setState(() {
      _busy = true;
      _activity = 'Mentés';
    });
    try {
      final saved = await widget.storage.saveTextFile(
        location,
        fileId: window.isNew ? null : window.file?.id,
        parentId: window.parentId,
        name: window.name,
        content: window.content,
      );
      if (!mounted) return false;
      setState(() {
        window
          ..file = saved
          ..name = saved.name
          ..isNew = false
          ..dirty = false;
      });
      _fileParents[saved.id] = window.parentId ?? location.value;
      _profileSettings = Map<String, dynamic>.from(_profileSettings)
        ..['lastEditedFileId'] = saved.id;
      _rememberFile(saved);
      await _persistProfile();
      if (_currentFolderId == window.parentId) await _refreshFiles();
      _notify('Mentve.');
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
        });
      }
    }
  }

  Future<void> _createFolder() async {
    final location = _location;
    final parentId = _currentFolderId;
    if (location == null || parentId == null) return;
    final name = await _askName('Új mappa', 'Mappanév');
    if (name == null || name.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _activity = 'Mappa létrehozása';
      _error = null;
    });
    try {
      await widget.storage.createFolder(
        location,
        parentId: parentId,
        name: name,
      );
      await _refreshFiles();
      if (mounted) _notify('Mappa létrehozva.');
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
        });
      }
    }
  }

  Future<String?> _askName(String title, String hint, [String? initial]) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(hintText: hint),
              onSubmitted: (value) => Navigator.pop(context, value),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Mégse'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, controller.text),
                child: const Text('Kész'),
              ),
            ],
          ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _uploadFiles() async {
    final location = _location;
    final parentId = _currentFolderId;
    if (location == null || parentId == null) return;
    if (_uploadsSettled != null) return;
    final uploadsSettled = Completer<void>();
    _uploadsSettled = uploadsSettled;
    _uploadFailure = null;
    try {
      final pickedFiles = await FilePicker.pickFiles(
        dialogTitle: 'Fájlok hozzáadása a D mappához',
      );
      if (pickedFiles.isEmpty) return;
      setState(() {
        _busy = true;
        _activity = 'Fájlok feltöltése';
        _activityProgress = 0;
        _error = null;
      });
      for (var index = 0; index < pickedFiles.length; index++) {
        final picked = pickedFiles[index];
        final bytes = await picked.readAsBytes();
        await widget.storage.uploadFile(
          location,
          parentId: parentId,
          name: picked.name,
          bytes: bytes,
        );
        if (mounted) {
          setState(() {
            _activityProgress = (index + 1) / pickedFiles.length;
            _activity =
                'Fájlok feltöltése (${index + 1}/${pickedFiles.length})';
          });
        }
      }
      await _refreshFiles();
      if (mounted) _notify('Feltöltés kész.');
    } catch (error) {
      _uploadFailure = _errorMessage(error);
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      uploadsSettled.complete();
      if (identical(_uploadsSettled, uploadsSettled)) _uploadsSettled = null;
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
          _activityProgress = null;
        });
      }
    }
  }

  Future<void> _downloadFile(WorkspaceFile file) async {
    final location = _location;
    if (location == null) return;
    setState(() {
      _busy = true;
      _activity = 'Fájl letöltése';
      _error = null;
    });
    try {
      final bytes = await widget.storage.downloadFile(file);
      final saved = await FilePicker.saveFile(
        fileName: file.name,
        bytes: Uint8List.fromList(bytes),
        dialogTitle: 'Fájl mentése',
      );
      if (saved != null && mounted) _notify('Letöltés kész.');
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activity = null;
        });
      }
    }
  }

  Future<void> _renameFile(WorkspaceFile file) async {
    final name = await _askName('Átnevezés', 'Új név', file.name);
    if (name == null || name.trim().isEmpty) return;
    try {
      await widget.storage.renameFile(file, name);
      final renamed = WorkspaceFile(
        id: file.id,
        name: name,
        modified: DateTime.now(),
        mimeType: file.mimeType,
      );
      setState(() {
        for (final collection in [_recentFiles, _favoriteFiles]) {
          final index = collection.indexWhere((item) => item.id == file.id);
          if (index >= 0) collection[index] = renamed;
        }
      });
      await _persistProfile();
      await _refreshFiles();
      if (mounted) _notify('Átnevezve.');
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    }
  }

  Future<void> _deleteFile(WorkspaceFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Törlés'),
            content: Text('Biztosan törlöd ezt: ${file.name}?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Mégse'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Törlés'),
              ),
            ],
          ),
    );
    if (confirmed != true) return;
    try {
      await widget.storage.deleteFile(file);
      setState(() {
        _recentFiles.removeWhere((item) => item.id == file.id);
        _favoriteFiles.removeWhere((item) => item.id == file.id);
        _fileParents.remove(file.id);
      });
      await _persistProfile();
      await _refreshFiles();
      if (mounted) _notify('Törölve.');
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    }
  }

  void _navigateToCrumb(int index) {
    if (index < 0 || index >= _crumbs.length) return;
    setState(() {
      _crumbs.removeRange(index + 1, _crumbs.length);
      _currentFolderId = _crumbs[index].id;
      _search = '';
      _searchController.clear();
    });
    _refreshFiles();
  }

  void _focusWindow(_OSWindow window) {
    if (_windows.lastOrNull == window) return;
    setState(() {
      window.minimized = false;
      _windows
        ..remove(window)
        ..add(window);
    });
  }

  void _closeWindow(_OSWindow window) {
    setState(() => _windows.remove(window));
    window.dispose();
  }

  Future<bool> _waitForCloudWrites() async {
    try {
      while (_busy) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      while (_uploadsSettled != null) {
        await _uploadsSettled!.future;
      }
      await _profileSaveQueue;
      final uploadFailure = _uploadFailure;
      if (uploadFailure != null) {
        if (mounted) {
          setState(
            () => _error = 'A feltöltés nem fejeződött be: $uploadFailure',
          );
        }
        return false;
      }
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
      return false;
    }
  }

  Future<void> _requestCloseWindow(_OSWindow window) async {
    if (window.dirty) {
      final choice = await showDialog<String>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Nem mentett módosítások'),
              content: Text('Mented a(z) ${window.name} fájlt bezárás előtt?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, 'cancel'),
                  child: const Text('Mégse'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, 'discard'),
                  child: const Text('Elvetés'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, 'save'),
                  child: const Text('Mentés és bezárás'),
                ),
              ],
            ),
      );
      if (choice == null || choice == 'cancel') return;
      if (choice == 'save' && !await _saveEditor(window)) return;
    }
    if (!await _waitForCloudWrites() || !mounted) return;
    _closeWindow(window);
  }

  void _minimizeWindow(_OSWindow window) =>
      setState(() => window.minimized = true);

  void _toggleMaximize(_OSWindow window) =>
      setState(() => window.maximized = !window.maximized);

  _OSWindow? get _activeWindow =>
      _windows.reversed.where((window) => !window.minimized).firstOrNull;

  Future<void> _saveFocusedEditor() async {
    final window = _activeWindow;
    if (window?.app == _ShellApp.editor) {
      await _saveEditor(window!);
    }
  }

  void _closeFocusedWindow() {
    final window = _activeWindow;
    if (window == null) return;
    unawaited(_requestCloseWindow(window));
  }

  void _focusNextWindow() {
    final visible = _windows.where((window) => !window.minimized).toList();
    if (visible.length < 2) return;
    final active = visible.last;
    final nextIndex =
        (visible.indexOf(active) - 1 + visible.length) % visible.length;
    final next = visible[nextIndex];
    _focusWindow(next);
  }

  Map<ShortcutActivator, VoidCallback> _buildShortcutActions() {
    final actions = <_ShortcutAction, VoidCallback>{
      _ShortcutAction.launcher: _openLauncher,
      _ShortcutAction.minimize: () {
        final window = _activeWindow;
        if (window != null) _minimizeWindow(window);
      },
      _ShortcutAction.maximize: () {
        final window = _activeWindow;
        if (window != null) _toggleMaximize(window);
      },
      _ShortcutAction.save: _saveFocusedEditor,
      _ShortcutAction.close: _closeFocusedWindow,
      _ShortcutAction.lock: widget.onLock,
      _ShortcutAction.switchWindow: _focusNextWindow,
      _ShortcutAction.refreshFiles: () {
        if (_activeWindow?.app == _ShellApp.files) _refreshFiles();
      },
      _ShortcutAction.newText: () {
        if (_activeWindow?.app == _ShellApp.files) _openNewText();
      },
    };
    final bindings = _shortcutBindings();
    return {
      for (final entry in actions.entries)
        _shortcutActivator(bindings[entry.key]!, superKey: _superKey):
            entry.value,
    };
  }

  void _moveWindow(_OSWindow window, Offset delta, Size bounds) {
    final maxX = (bounds.width - 420).clamp(0, double.infinity).toDouble();
    final maxY = (bounds.height - 402).clamp(0, double.infinity).toDouble();
    window.position = Offset(
      (window.position.dx + delta.dx).clamp(0, maxX).toDouble(),
      (window.position.dy + delta.dy).clamp(0, maxY).toDouble(),
    );
  }

  void _resizeWindow(
    _OSWindow window,
    Offset delta,
    Size bounds,
    bool fromLeft,
    bool fromTop,
  ) {
    if (window.maximized) return;
    final oldSize = window.size;
    final oldPosition = window.position;
    final width =
        (oldSize.width + (fromLeft ? -delta.dx : delta.dx))
            .clamp(bounds.width.clamp(1, 420), bounds.width)
            .toDouble();
    final availableHeight = (bounds.height - 82).clamp(1, double.infinity);
    final height =
        (oldSize.height + (fromTop ? -delta.dy : delta.dy))
            .clamp(availableHeight.clamp(1, 320), availableHeight)
            .toDouble();
    final position = Offset(
      (oldPosition.dx + (fromLeft ? oldSize.width - width : 0))
          .clamp(0, (bounds.width - width).clamp(0, double.infinity))
          .toDouble(),
      (oldPosition.dy + (fromTop ? oldSize.height - height : 0))
          .clamp(0, (bounds.height - 82 - height).clamp(0, double.infinity))
          .toDouble(),
    );
    window
      ..position = position
      ..size = Size(width, height);
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return PopScope<Object?>(
      canPop: _allowSystemPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestSystemPop());
      },
      child: CallbackShortcuts(
        bindings: _buildShortcutActions(),
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 760;
                final hasVisibleWindows = _windows.any(
                  (window) => !window.minimized,
                );
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (compact)
                      ColoredBox(color: palette.background)
                    else
                      RepaintBoundary(
                        child: _DesktopWallpaper(
                          palette: palette,
                          imageBytes: _wallpaperBytes,
                        ),
                      ),
                    if (!compact) _desktopShortcuts(palette),
                    if (compact && !hasVisibleWindows) _mobileHome(palette),
                    for (final window in _windows.where(
                      (item) => !item.minimized,
                    ))
                      _windowView(
                        window,
                        palette,
                        compact,
                        constraints.biggest,
                      ),
                    if (!compact) _dock(palette, false),
                    if (_launcherVisible && compact)
                      _MobileLauncherSheet(
                        palette: palette,
                        searchController: _launcherSearch,
                        focusNode: _launcherFocus,
                        onClose: _closeLauncher,
                        onLaunch: _launchFromLauncher,
                        onQuickAdd: _quickAddTodo,
                        onLock: _lockFromLauncher,
                      ),
                    if (_launcherVisible && !compact)
                      _LauncherOverlay(
                        palette: palette,
                        searchController: _launcherSearch,
                        focusNode: _launcherFocus,
                        onClose: _closeLauncher,
                        onLaunch: _launchFromLauncher,
                        onQuickAdd: _quickAddTodo,
                        onLock: _lockFromLauncher,
                      ),
                    if (_activity != null ||
                        _error != null ||
                        _notices.isNotEmpty)
                      Positioned(
                        top: compact ? 12 : 20,
                        right: compact ? 12 : 22,
                        width: compact ? 280 : 320,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_error != null)
                              _ErrorToast(
                                message: _error!,
                                palette: palette,
                                onCopy: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: _error!),
                                  );
                                  if (mounted) _notify('Hibaüzenet kimásolva.');
                                },
                                onClose: () => setState(() => _error = null),
                              ),
                            if (_activity != null)
                              _OSStatusCard(
                                message: _activity!,
                                palette: palette,
                                progress: _activityProgress,
                                activity: true,
                              ),
                            for (final notice in _notices)
                              _OSStatusCard(
                                key: ValueKey('notice-${notice.id}'),
                                message: notice.message,
                                palette: palette,
                                progress: 1,
                                onClose: () {
                                  _noticeTimers.remove(notice.id)?.cancel();
                                  setState(
                                    () => _notices.removeWhere(
                                      (item) => item.id == notice.id,
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _desktopShortcuts(DPalette palette) => Positioned(
    top: 36,
    left: 34,
    child: Column(
      children: [
        _DesktopShortcut(
          icon: Icons.folder_copy_rounded,
          label: 'Fájlok',
          palette: palette,
          onTap: () => _launch(_ShellApp.files),
        ),
        const SizedBox(height: 22),
        _DesktopShortcut(
          icon: Icons.tune_rounded,
          label: 'Beállítások',
          palette: palette,
          onTap: () => _launch(_ShellApp.settings),
        ),
        const SizedBox(height: 22),
        _DesktopShortcut(
          icon: Icons.edit_note_rounded,
          label: 'Szövegszerkesztő',
          palette: palette,
          onTap: _launchStandaloneEditor,
        ),
        const SizedBox(height: 22),
        _DesktopShortcut(
          icon: Icons.task_alt_rounded,
          label: 'TODO',
          palette: palette,
          onTap: () => _launch(_ShellApp.todos),
        ),
      ],
    ),
  );

  Widget _mobileHome(DPalette palette) => Positioned.fill(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (details) {
        _mobileLauncherDragFromTop = details.localPosition.dy < 150;
        _mobileLauncherDragDistance = 0;
      },
      onVerticalDragUpdate: (details) {
        if (!_mobileLauncherDragFromTop) return;
        _mobileLauncherDragDistance += details.delta.dy;
        if (_mobileLauncherDragDistance >= 72 && !_launcherVisible) {
          _mobileLauncherDragFromTop = false;
          _openLauncher(focus: false);
        }
      },
      onVerticalDragEnd: (_) {
        _mobileLauncherDragFromTop = false;
        _mobileLauncherDragDistance = 0;
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.muted.withValues(alpha: .42),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.accentSoft,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Text(
                      'D',
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'D',
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.8,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Indító',
                    onPressed: () => _openLauncher(focus: false),
                    icon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: palette.muted,
                      size: 28,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.42,
                  children: [
                    _MobileAppTile(
                      key: const ValueKey('mobile-app-files'),
                      icon: Icons.folder_copy_rounded,
                      label: 'Fájlok',
                      palette: palette,
                      onTap: () => _launch(_ShellApp.files),
                    ),
                    _MobileAppTile(
                      key: const ValueKey('mobile-app-editor'),
                      icon: Icons.edit_note_rounded,
                      label: 'Szövegszerkesztő',
                      palette: palette,
                      onTap: _launchStandaloneEditor,
                    ),
                    _MobileAppTile(
                      key: const ValueKey('mobile-app-todos'),
                      icon: Icons.task_alt_rounded,
                      label: 'TODO',
                      palette: palette,
                      onTap: () => _launch(_ShellApp.todos),
                    ),
                    _MobileAppTile(
                      key: const ValueKey('mobile-app-settings'),
                      icon: Icons.tune_rounded,
                      label: 'Beállítások',
                      palette: palette,
                      onTap: () => _launch(_ShellApp.settings),
                    ),
                  ],
                ),
              ),
              Center(
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: palette.muted.withValues(alpha: .62),
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _dock(DPalette palette, bool compact) {
    final activeApps = _windows.map((window) => window.app).toSet();
    return Positioned(
      left: 0,
      right: 0,
      bottom: compact ? 12 : 18,
      child: Center(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 9 : 12,
            vertical: compact ? 8 : 9,
          ),
          decoration: BoxDecoration(
            color: palette.surface.withValues(alpha: .82),
            borderRadius: BorderRadius.circular(23),
            border: Border.all(color: Colors.white.withValues(alpha: .52)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF24313A).withValues(alpha: .16),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DockIcon(
                icon: Icons.apps_rounded,
                label: 'Indító',
                selected: false,
                palette: palette,
                onTap: _openLauncher,
              ),
              const SizedBox(width: 8),
              _DockIcon(
                icon: Icons.folder_copy_rounded,
                label: 'Fájlok',
                selected: activeApps.contains(_ShellApp.files),
                palette: palette,
                onTap: () => _launch(_ShellApp.files),
              ),
              const SizedBox(width: 8),
              _DockIcon(
                icon: Icons.tune_rounded,
                label: 'Beállítások',
                selected: activeApps.contains(_ShellApp.settings),
                palette: palette,
                onTap: () => _launch(_ShellApp.settings),
              ),
              const SizedBox(width: 8),
              _DockIcon(
                icon: Icons.edit_note_rounded,
                label: 'Szövegszerkesztő',
                selected: activeApps.contains(_ShellApp.editor),
                palette: palette,
                onTap: _launchStandaloneEditor,
              ),
              const SizedBox(width: 8),
              _DockIcon(
                icon: Icons.task_alt_rounded,
                label: 'TODO',
                selected: activeApps.contains(_ShellApp.todos),
                palette: palette,
                onTap: () => _launch(_ShellApp.todos),
              ),
              for (final window in _windows.where(
                (window) => window.app == _ShellApp.editor,
              )) ...[
                const SizedBox(width: 8),
                _DockIcon(
                  icon: Icons.edit_note_rounded,
                  label: window.title,
                  selected: !window.minimized,
                  palette: palette,
                  onTap: () => _focusWindow(window),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _windowView(
    _OSWindow window,
    DPalette palette,
    bool compact,
    Size bounds,
  ) => ValueListenableBuilder<int>(
    valueListenable: window.layoutRevision,
    builder: (context, _, _) {
      final position =
          compact
              ? Offset.zero
              : window.maximized
              ? const Offset(18, 18)
              : window.position;
      final size =
          compact
              ? bounds
              : window.maximized
              ? Size(bounds.width - 36, bounds.height - 104)
              : Size(
                window.size.width
                    .clamp(
                      420,
                      (bounds.width - window.position.dx)
                          .clamp(420, bounds.width)
                          .toDouble(),
                    )
                    .toDouble(),
                window.size.height
                    .clamp(
                      320,
                      (bounds.height - window.position.dy - 82)
                          .clamp(320, bounds.height)
                          .toDouble(),
                    )
                    .toDouble(),
              );
      return AnimatedPositioned(
        duration:
            _draggingWindowId == window.id
                ? Duration.zero
                : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        left: position.dx,
        top: position.dy,
        width: size.width,
        height: size.height,
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: .96, end: 1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder:
                (context, scale, child) => Opacity(
                  opacity: scale.clamp(0, 1),
                  child: Transform.scale(scale: scale, child: child),
                ),
            child: _OSWindowFrame(
              key: ValueKey(window.id),
              window: window,
              palette: palette,
              compact: compact,
              onFocus: () => _focusWindow(window),
              onDragStart: () => setState(() => _draggingWindowId = window.id),
              onDragEnd: () => setState(() => _draggingWindowId = null),
              onMove: (delta) => _moveWindow(window, delta, bounds),
              onResize:
                  (delta, fromLeft, fromTop) =>
                      _resizeWindow(window, delta, bounds, fromLeft, fromTop),
              onResizeStart: () {
                _focusWindow(window);
                setState(() => _draggingWindowId = window.id);
              },
              onResizeEnd: () => setState(() => _draggingWindowId = null),
              onMinimize: () => _minimizeWindow(window),
              onMaximize: () => _toggleMaximize(window),
              onClose: () => unawaited(_requestCloseWindow(window)),
              child: switch (window.app) {
                _ShellApp.files => _FileManagerPane(
                  files: _files,
                  crumbs: _crumbs,
                  location: _location,
                  loading: _loading,
                  busy: _busy,
                  searchController: _searchController,
                  searchFocusNode: _fileSearchFocus,
                  search: _search,
                  palette: palette,
                  compact: compact,
                  onSearch: (value) => setState(() => _search = value),
                  onConnect: _ensureDrive,
                  onRefresh: _refreshFiles,
                  onNewFolder: _createFolder,
                  onNewText: _openNewText,
                  onUpload: _uploadFiles,
                  onNavigate: _navigateToCrumb,
                  onOpen: _openFile,
                  onOpenFolderInEditor: _openFolderInEditor,
                  recentFiles: _recentFiles,
                  favoriteFiles: _favoriteFiles,
                  selectedTab: _fileTab,
                  onTabChanged: (tab) => setState(() => _fileTab = tab),
                  isFavorite:
                      (file) =>
                          _favoriteFiles.any((item) => item.id == file.id),
                  onToggleFavorite: _toggleFavorite,
                  onRename: _renameFile,
                  onDelete: _deleteFile,
                  onDownload: _downloadFile,
                ),
                _ShellApp.settings => _SettingsPane(
                  palette: palette,
                  selectedTheme: widget.paletteChoice,
                  page: _settingsPage,
                  onPageChanged: (page) => setState(() => _settingsPage = page),
                  onThemeChanged: _saveTheme,
                  wallpaperBytes: _wallpaperBytes,
                  onSelectWallpaper: _selectWallpaper,
                  onResetWallpaper: _resetWallpaper,
                  shortcuts: _shortcutBindings(),
                  onShortcutChanged: _setShortcut,
                  superKey: _superKey,
                  onSuperKeyChanged: _setSuperKey,
                  identity: widget.storage.signedInIdentity,
                  profile: _profileSettings,
                  loadingProfile: _loadingProfile,
                  searchController: _settingsSearchController,
                  searchFocusNode: _settingsSearchFocus,
                  searchQuery: _settingsSearch,
                  onSearchChanged:
                      (value) => setState(() => _settingsSearch = value),
                  downloadProfileImage: _downloadProfileImage,
                  onSelectProfileImage: _selectProfileImage,
                  onResetProfileImage: _resetProfileImage,
                  onChangeSharedPin: _changeSharedPin,
                  onLock: widget.onLock,
                ),
                _ShellApp.editor => _EditorPane(
                  key: ValueKey('editor-${window.id}'),
                  window: window,
                  files: _files,
                  palette: palette,
                  compact: compact,
                  busy: _busy,
                  onChange:
                      (name, content) => setState(() {
                        window
                          ..name = name
                          ..content = content
                          ..dirty = true;
                      }),
                  onSave: () => _saveEditor(window),
                  onClose: () => unawaited(_requestCloseWindow(window)),
                  onOpenFiles: () => _launch(_ShellApp.files),
                  onOpenWorkspaceEntry: _openFile,
                ),
                _ShellApp.todos => TodoWorkspace(
                  key: ValueKey('todos-${window.id}'),
                  tasks: List.unmodifiable(_todos),
                  onChanged: _saveTodos,
                ),
              },
            ),
          ),
        ),
      );
    },
  );
}

class _MobileAppTile extends StatelessWidget {
  const _MobileAppTile({
    required this.icon,
    required this.label,
    required this.palette,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final DPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: palette.surface,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: palette.accentSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: palette.accent, size: 23),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MobileLauncherSheet extends StatelessWidget {
  const _MobileLauncherSheet({
    required this.palette,
    required this.searchController,
    required this.focusNode,
    required this.onClose,
    required this.onLaunch,
    required this.onQuickAdd,
    required this.onLock,
  });

  final DPalette palette;
  final TextEditingController searchController;
  final FocusNode focusNode;
  final VoidCallback onClose;
  final ValueChanged<_ShellApp> onLaunch;
  final VoidCallback onQuickAdd;
  final VoidCallback onLock;

  static const _apps = <(_ShellApp, String, IconData)>[
    (_ShellApp.files, 'Fájlok', Icons.folder_copy_rounded),
    (_ShellApp.editor, 'Szövegszerkesztő', Icons.edit_note_rounded),
    (_ShellApp.todos, 'TODO', Icons.task_alt_rounded),
    (_ShellApp.settings, 'Beállítások', Icons.tune_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final height =
        (MediaQuery.sizeOf(context).height * .78).clamp(0.0, 680.0).toDouble();
    return Positioned.fill(
      child: Material(
        key: const ValueKey('mobile-launcher-sheet'),
        color: Colors.transparent,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: ColoredBox(color: Colors.black.withValues(alpha: .24)),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: SafeArea(
                bottom: false,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: -1, end: 0),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  builder:
                      (context, value, child) => FractionalTranslation(
                        translation: Offset(0, value),
                        child: child,
                      ),
                  child: SizedBox(
                    height: height,
                    child: Container(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .18),
                            blurRadius: 30,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: StatefulBuilder(
                        builder: (context, setState) {
                          final query =
                              searchController.text.trim().toLowerCase();
                          final matches =
                              _apps
                                  .where(
                                    (app) =>
                                        app.$2.toLowerCase().contains(query),
                                  )
                                  .toList();
                          final showLock =
                              query.isEmpty || 'zárolás lock'.contains(query);
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                            child: Column(
                              children: [
                                GestureDetector(
                                  onVerticalDragEnd: (details) {
                                    final velocity = details.primaryVelocity;
                                    if (velocity != null && velocity > 450) {
                                      onClose();
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: Center(
                                      child: Container(
                                        width: 38,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: palette.muted.withValues(
                                            alpha: .4,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: searchController,
                                  focusNode: focusNode,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    hintText: 'Keresés',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                    ),
                                    filled: true,
                                    fillColor: palette.background,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(15),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Expanded(
                                  child:
                                      matches.isEmpty && !showLock
                                          ? Center(
                                            child: Text(
                                              'Nincs találat',
                                              style: TextStyle(
                                                color: palette.muted,
                                              ),
                                            ),
                                          )
                                          : GridView.count(
                                            crossAxisCount: 2,
                                            crossAxisSpacing: 10,
                                            mainAxisSpacing: 10,
                                            childAspectRatio: 1.65,
                                            children: [
                                              for (final app in matches)
                                                _MobileAppTile(
                                                  icon: app.$3,
                                                  label: app.$2,
                                                  palette: palette,
                                                  onTap: () => onLaunch(app.$1),
                                                ),
                                              if (showLock)
                                                _MobileAppTile(
                                                  key: const ValueKey(
                                                    'mobile-launcher-lock',
                                                  ),
                                                  icon:
                                                      Icons
                                                          .lock_outline_rounded,
                                                  label: 'Zárolás',
                                                  palette: palette,
                                                  onTap: onLock,
                                                ),
                                            ],
                                          ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: onQuickAdd,
                                    icon: const Icon(Icons.add_task_rounded),
                                    label: const Text('Gyors feladat'),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LauncherOverlay extends StatelessWidget {
  const _LauncherOverlay({
    required this.palette,
    required this.searchController,
    required this.focusNode,
    required this.onClose,
    required this.onLaunch,
    required this.onQuickAdd,
    required this.onLock,
  });

  final DPalette palette;
  final TextEditingController searchController;
  final FocusNode focusNode;
  final VoidCallback onClose;
  final ValueChanged<_ShellApp> onLaunch;
  final VoidCallback onQuickAdd;
  final VoidCallback onLock;

  static const _apps = <(_ShellApp, String, IconData)>[
    (_ShellApp.files, 'Fájlok', Icons.folder_copy_rounded),
    (_ShellApp.editor, 'Szövegszerkesztő', Icons.edit_note_rounded),
    (_ShellApp.todos, 'TODO', Icons.task_alt_rounded),
    (_ShellApp.settings, 'Beállítások', Icons.tune_rounded),
  ];

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: Material(
      color: Colors.black.withValues(alpha: .28),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClose,
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Focus(
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.escape) {
                  onClose();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: StatefulBuilder(
                builder: (context, setState) {
                  final width = (MediaQuery.sizeOf(context).width - 32).clamp(
                    0.0,
                    440.0,
                  );
                  final query = searchController.text.trim().toLowerCase();
                  final matches =
                      _apps
                          .where((app) => app.$2.toLowerCase().contains(query))
                          .toList();
                  final showLock =
                      query.isEmpty || 'zárolás lock'.contains(query);
                  final showQuickAdd =
                      query.isEmpty ||
                      'gyors feladat jegyzet'.split(' ').any(query.contains);
                  return TweenAnimationBuilder<double>(
                    tween: Tween(begin: .94, end: 1),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    builder:
                        (context, scale, child) => Opacity(
                          opacity: scale.clamp(0, 1),
                          child: Transform.scale(scale: scale, child: child),
                        ),
                    child: Container(
                      width: width,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.surface.withValues(alpha: .97),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .5),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .2),
                            blurRadius: 40,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            controller: searchController,
                            focusNode: focusNode,
                            autofocus: true,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) {
                              if (showLock && matches.isEmpty) {
                                onLock();
                              } else if (showQuickAdd && matches.isEmpty) {
                                onQuickAdd();
                              } else if (matches.isNotEmpty) {
                                onLaunch(matches.first.$1);
                              }
                            },
                            decoration: InputDecoration(
                              hintText: 'Alkalmazás keresése',
                              prefixIcon: const Icon(Icons.search_rounded),
                              filled: true,
                              fillColor: palette.background,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(13),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (matches.isEmpty && !showQuickAdd && !showLock)
                            Padding(
                              padding: const EdgeInsets.all(18),
                              child: Text(
                                'Nincs találat',
                                style: TextStyle(color: palette.muted),
                              ),
                            )
                          else
                            for (final app in matches)
                              Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(11),
                                child: ListTile(
                                  dense: true,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  leading: Icon(app.$3, color: palette.accent),
                                  title: Text(
                                    app.$2,
                                    style: TextStyle(
                                      color: palette.ink,
                                      fontSize: 13,
                                    ),
                                  ),
                                  trailing: Icon(
                                    Icons.north_west_rounded,
                                    size: 15,
                                    color: palette.muted,
                                  ),
                                  onTap: () => onLaunch(app.$1),
                                ),
                              ),
                          if (showLock)
                            Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                              child: ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                leading: Icon(
                                  Icons.lock_outline_rounded,
                                  color: palette.accent,
                                ),
                                title: Text(
                                  'Zárolás',
                                  style: TextStyle(
                                    color: palette.ink,
                                    fontSize: 13,
                                  ),
                                ),
                                onTap: onLock,
                              ),
                            ),
                          if (showQuickAdd)
                            Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                              child: ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                leading: Icon(
                                  Icons.add_task_rounded,
                                  color: palette.accent,
                                ),
                                title: Text(
                                  'Gyors feladat',
                                  style: TextStyle(
                                    color: palette.ink,
                                    fontSize: 13,
                                  ),
                                ),
                                onTap: onQuickAdd,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _DesktopWallpaper extends StatelessWidget {
  const _DesktopWallpaper({required this.palette, this.imageBytes});

  final DPalette palette;
  final Uint8List? imageBytes;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.background, palette.accentSoft],
          ),
        ),
      ),
      if (imageBytes != null) Image.memory(imageBytes!, fit: BoxFit.cover),
      if (imageBytes != null)
        ColoredBox(color: Colors.black.withValues(alpha: .18)),
      if (imageBytes == null) ...[
        Positioned(
          top: -180,
          right: -100,
          child: _WallpaperOrb(size: 540, color: palette.accent),
        ),
        Positioned(
          bottom: -240,
          left: -120,
          child: _WallpaperOrb(size: 620, color: palette.muted),
        ),
        Positioned(
          right: -140,
          bottom: 60,
          child: _WallpaperOrb(size: 360, color: palette.accent),
        ),
      ],
    ],
  );
}

class _WallpaperOrb extends StatelessWidget {
  const _WallpaperOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: .56), color.withValues(alpha: 0)],
        ),
      ),
    ),
  );
}

class _OSWindowFrame extends StatelessWidget {
  const _OSWindowFrame({
    required this.window,
    required this.palette,
    required this.compact,
    required this.onFocus,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onMove,
    required this.onResize,
    required this.onResizeStart,
    required this.onResizeEnd,
    required this.onMinimize,
    required this.onMaximize,
    required this.onClose,
    required this.child,
    super.key,
  });

  final _OSWindow window;
  final DPalette palette;
  final bool compact;
  final VoidCallback onFocus;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final ValueChanged<Offset> onMove;
  final void Function(Offset delta, bool fromLeft, bool fromTop) onResize;
  final VoidCallback onResizeStart;
  final VoidCallback onResizeEnd;
  final VoidCallback onMinimize;
  final VoidCallback onMaximize;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onFocus,
      child: Material(
        color: palette.surface,
        elevation: compact ? 0 : 20,
        shadowColor: const Color(0xFF17252E).withValues(alpha: .22),
        borderRadius: BorderRadius.circular(compact ? 0 : 17),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: Colors.white.withValues(alpha: compact ? 0 : .64),
                ),
                borderRadius: BorderRadius.circular(compact ? 0 : 17),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: compact ? 54 : 48,
                    child: Row(
                      children: [
                        if (compact)
                          _WindowControl(
                            icon: Icons.arrow_back_rounded,
                            palette: palette,
                            onTap: onClose,
                          )
                        else
                          const SizedBox(width: 14),
                        Expanded(
                          child: MouseRegion(
                            cursor:
                                compact
                                    ? SystemMouseCursors.basic
                                    : SystemMouseCursors.move,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart:
                                  compact
                                      ? null
                                      : (_) {
                                        onFocus();
                                        onDragStart();
                                      },
                              onPanUpdate:
                                  compact
                                      ? null
                                      : (details) => onMove(details.delta),
                              onPanEnd: compact ? null : (_) => onDragEnd(),
                              onPanCancel: compact ? null : onDragEnd,
                              onDoubleTap: compact ? null : onMaximize,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    window.icon,
                                    color: palette.accent,
                                    size: compact ? 18 : 16,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      window.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.ink,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -.15,
                                      ),
                                    ),
                                  ),
                                  if (window.app == _ShellApp.editor &&
                                      window.dirty)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: Icon(
                                        Icons.circle,
                                        size: 6,
                                        color: palette.accent,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (compact)
                          const SizedBox(width: 44)
                        else ...[
                          _WindowControl(
                            icon: Icons.remove_rounded,
                            palette: palette,
                            onTap: onMinimize,
                            small: true,
                          ),
                          _WindowControl(
                            icon:
                                window.maximized
                                    ? Icons.filter_none_rounded
                                    : Icons.crop_square_rounded,
                            palette: palette,
                            onTap: onMaximize,
                            small: true,
                          ),
                          _WindowControl(
                            icon: Icons.close_rounded,
                            palette: palette,
                            onTap: onClose,
                            color: const Color(0xFFE7786D),
                            small: true,
                          ),
                          const SizedBox(width: 32),
                        ],
                      ],
                    ),
                  ),
                  Divider(height: 1, color: palette.line),
                  Expanded(child: child),
                ],
              ),
            ),
            if (!compact) ...[
              _resizeHandle(
                key: const ValueKey('resize-top-left'),
                left: true,
                top: true,
                cursor: SystemMouseCursors.resizeUpLeft,
                onResize: onResize,
                onResizeStart: onResizeStart,
                onResizeEnd: onResizeEnd,
              ),
              _resizeHandle(
                key: const ValueKey('resize-top-right'),
                left: false,
                top: true,
                cursor: SystemMouseCursors.resizeUpRight,
                onResize: onResize,
                onResizeStart: onResizeStart,
                onResizeEnd: onResizeEnd,
              ),
              _resizeHandle(
                key: const ValueKey('resize-bottom-left'),
                left: true,
                top: false,
                cursor: SystemMouseCursors.resizeDownLeft,
                onResize: onResize,
                onResizeStart: onResizeStart,
                onResizeEnd: onResizeEnd,
              ),
              _resizeHandle(
                key: const ValueKey('resize-bottom-right'),
                left: false,
                top: false,
                cursor: SystemMouseCursors.resizeDownRight,
                icon: Icons.drag_handle_rounded,
                onResize: onResize,
                onResizeStart: onResizeStart,
                onResizeEnd: onResizeEnd,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resizeHandle({
    required Key key,
    required bool left,
    required bool top,
    required MouseCursor cursor,
    required void Function(Offset delta, bool fromLeft, bool fromTop) onResize,
    required VoidCallback onResizeStart,
    required VoidCallback onResizeEnd,
    IconData? icon,
  }) => Positioned(
    key: key,
    left: left ? 0 : null,
    right: left ? null : 0,
    top: top ? 0 : null,
    bottom: top ? null : 0,
    child: MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => onResizeStart(),
        onPanUpdate: (details) => onResize(details.delta, left, top),
        onPanEnd: (_) => onResizeEnd(),
        onPanCancel: onResizeEnd,
        child: SizedBox(
          width: 28,
          height: 28,
          child:
              icon == null
                  ? null
                  : Icon(
                    icon,
                    size: 13,
                    color: palette.muted.withValues(alpha: .8),
                  ),
        ),
      ),
    ),
  );
}

class _WindowControl extends StatelessWidget {
  const _WindowControl({
    required this.icon,
    required this.palette,
    required this.onTap,
    this.color,
    this.small = false,
  });

  final IconData icon;
  final DPalette palette;
  final VoidCallback onTap;
  final Color? color;
  final bool small;

  @override
  Widget build(BuildContext context) => Tooltip(
    message:
        icon == Icons.close_rounded
            ? 'Bezárás'
            : icon == Icons.remove_rounded
            ? 'Kis méret'
            : 'Teljes méret',
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: small ? 28 : 42,
        height: small ? 32 : 44,
        child:
            small
                ? Center(
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color:
                          color ??
                          (icon == Icons.remove_rounded
                              ? const Color(0xFFF4BF4F)
                              : const Color(0xFF61C554)),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 8,
                      color: Colors.white.withValues(alpha: .9),
                    ),
                  ),
                )
                : DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.accentSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(icon, size: 18, color: palette.ink),
                ),
      ),
    ),
  );
}

class _FileManagerPane extends StatelessWidget {
  const _FileManagerPane({
    required this.files,
    required this.crumbs,
    required this.location,
    required this.loading,
    required this.busy,
    required this.searchController,
    required this.searchFocusNode,
    required this.search,
    required this.palette,
    required this.compact,
    required this.onSearch,
    required this.onConnect,
    required this.onRefresh,
    required this.onNewFolder,
    required this.onNewText,
    required this.onUpload,
    required this.onNavigate,
    required this.onOpen,
    required this.onOpenFolderInEditor,
    required this.recentFiles,
    required this.favoriteFiles,
    required this.selectedTab,
    required this.onTabChanged,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onRename,
    required this.onDelete,
    required this.onDownload,
  });

  final List<WorkspaceFile> files;
  final List<_FolderCrumb> crumbs;
  final WorkspaceLocation? location;
  final bool loading;
  final bool busy;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String search;
  final DPalette palette;
  final bool compact;
  final ValueChanged<String> onSearch;
  final VoidCallback onConnect;
  final VoidCallback onRefresh;
  final VoidCallback onNewFolder;
  final VoidCallback onNewText;
  final VoidCallback onUpload;
  final ValueChanged<int> onNavigate;
  final ValueChanged<WorkspaceFile> onOpen;
  final ValueChanged<WorkspaceFile> onOpenFolderInEditor;
  final List<WorkspaceFile> recentFiles;
  final List<WorkspaceFile> favoriteFiles;
  final String selectedTab;
  final ValueChanged<String> onTabChanged;
  final bool Function(WorkspaceFile) isFavorite;
  final ValueChanged<WorkspaceFile> onToggleFavorite;
  final ValueChanged<WorkspaceFile> onRename;
  final ValueChanged<WorkspaceFile> onDelete;
  final ValueChanged<WorkspaceFile> onDownload;

  @override
  Widget build(BuildContext context) {
    final tabFiles = switch (selectedTab) {
      'recent' => recentFiles,
      'favorites' => favoriteFiles,
      _ => files,
    };
    final visibleFiles =
        tabFiles
            .where(
              (file) => file.name.toLowerCase().contains(search.toLowerCase()),
            )
            .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = compact || constraints.maxWidth < 500;
              return Row(
                children: [
                  _PaneIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Vissza',
                    palette: palette,
                    onTap:
                        crumbs.length > 1
                            ? () => onNavigate(crumbs.length - 2)
                            : null,
                  ),
                  if (!narrow)
                    _PaneIconButton(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Frissítés',
                      palette: palette,
                      onTap: location == null || busy ? null : onRefresh,
                    ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: TextField(
                        controller: searchController,
                        focusNode: searchFocusNode,
                        onChanged: onSearch,
                        style: TextStyle(color: palette.ink, fontSize: 12),
                        decoration: InputDecoration(
                          hintText: 'Keresés',
                          hintStyle: TextStyle(
                            color: palette.muted,
                            fontSize: 12,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: palette.muted,
                            size: 17,
                          ),
                          filled: true,
                          fillColor: palette.background.withValues(alpha: .78),
                          contentPadding: EdgeInsets.zero,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (narrow)
                    PopupMenuButton<String>(
                      tooltip: 'Fájlműveletek',
                      enabled: location != null && !busy,
                      icon: Icon(Icons.add_rounded, color: palette.accent),
                      onSelected: (action) {
                        switch (action) {
                          case 'folder':
                            onNewFolder();
                          case 'text':
                            onNewText();
                          case 'upload':
                            onUpload();
                          case 'refresh':
                            onRefresh();
                        }
                      },
                      itemBuilder:
                          (context) => [
                            const PopupMenuItem(
                              value: 'folder',
                              child: Text('Új mappa'),
                            ),
                            const PopupMenuItem(
                              value: 'text',
                              child: Text('Új szöveg'),
                            ),
                            const PopupMenuItem(
                              value: 'upload',
                              child: Text('Feltöltés'),
                            ),
                            const PopupMenuItem(
                              value: 'refresh',
                              child: Text('Frissítés'),
                            ),
                          ],
                    )
                  else ...[
                    _PaneIconButton(
                      icon: Icons.create_new_folder_outlined,
                      tooltip: 'Új mappa',
                      palette: palette,
                      onTap: location == null || busy ? null : onNewFolder,
                    ),
                    _PaneIconButton(
                      icon: Icons.note_add_outlined,
                      tooltip: 'Új szöveg',
                      palette: palette,
                      onTap: location == null || busy ? null : onNewText,
                    ),
                    _PaneIconButton(
                      icon: Icons.upload_file_rounded,
                      tooltip: 'Feltöltés',
                      palette: palette,
                      onTap: location == null || busy ? null : onUpload,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 14),
            children: [
              for (final (tab, label, icon) in <(String, String, IconData)>[
                ('all', 'Fájlok', Icons.folder_outlined),
                ('recent', 'Legutóbbi', Icons.schedule_rounded),
                ('favorites', 'Kedvencek', Icons.star_outline_rounded),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: selectedTab == tab,
                    onSelected: (_) => onTabChanged(tab),
                    avatar: Icon(icon, size: 15),
                    label: Text(label),
                    labelStyle: TextStyle(
                      color:
                          selectedTab == tab ? palette.accent : palette.muted,
                      fontSize: 10,
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    side: BorderSide.none,
                    backgroundColor: Colors.transparent,
                    selectedColor: palette.accentSoft,
                    showCheckmark: false,
                  ),
                ),
            ],
          ),
        ),
        if (selectedTab == 'all')
          SizedBox(
            height: 32,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 12),
              children: [
                for (var index = 0; index < crumbs.length; index++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (index > 0)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: palette.muted,
                        ),
                      TextButton(
                        onPressed: () => onNavigate(index),
                        style: TextButton.styleFrom(
                          foregroundColor:
                              index == crumbs.length - 1
                                  ? palette.ink
                                  : palette.muted,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 30),
                        ),
                        child: Text(
                          crumbs[index].name,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight:
                                index == crumbs.length - 1
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        Divider(height: 1, color: palette.line),
        Expanded(
          child:
              location == null
                  ? Center(
                    child: FilledButton.icon(
                      onPressed: busy ? null : onConnect,
                      icon: const Icon(Icons.cloud_outlined, size: 18),
                      label: const Text('Csatlakozás'),
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  )
                  : loading
                  ? Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.accent,
                    ),
                  )
                  : visibleFiles.isEmpty
                  ? Center(
                    child: Icon(
                      search.isEmpty
                          ? Icons.folder_open_rounded
                          : Icons.search_off_rounded,
                      size: 35,
                      color: palette.muted.withValues(alpha: .55),
                    ),
                  )
                  : LayoutBuilder(
                    builder: (context, constraints) {
                      final count =
                          constraints.maxWidth > 900
                              ? 6
                              : constraints.maxWidth > 650
                              ? 4
                              : constraints.maxWidth > 390
                              ? 3
                              : 2;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 17, 18, 90),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: count,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          mainAxisExtent: 118,
                        ),
                        itemCount: visibleFiles.length,
                        itemBuilder: (context, index) {
                          final file = visibleFiles[index];
                          return _DriveFileTile(
                            file: file,
                            palette: palette,
                            onOpen: () => onOpen(file),
                            onOpenFolderInEditor:
                                () => onOpenFolderInEditor(file),
                            favorite: isFavorite(file),
                            onToggleFavorite: () => onToggleFavorite(file),
                            onRename: () => onRename(file),
                            onDelete: () => onDelete(file),
                            onDownload: () => onDownload(file),
                          );
                        },
                      );
                    },
                  ),
        ),
      ],
    );
  }
}

class _DriveFileTile extends StatelessWidget {
  const _DriveFileTile({
    required this.file,
    required this.palette,
    required this.onOpen,
    required this.onOpenFolderInEditor,
    required this.favorite,
    required this.onToggleFavorite,
    required this.onRename,
    required this.onDelete,
    required this.onDownload,
  });

  final WorkspaceFile file;
  final DPalette palette;
  final VoidCallback onOpen;
  final VoidCallback onOpenFolderInEditor;
  final bool favorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(13),
      child: Ink(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: palette.line.withValues(alpha: .75)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 7, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    file.isFolder
                        ? Icons.folder_rounded
                        : file.isText
                        ? Icons.article_rounded
                        : Icons.insert_drive_file_rounded,
                    color:
                        file.isFolder
                            ? const Color(0xFFD39A4D)
                            : palette.accent,
                    size: 28,
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip:
                        favorite
                            ? 'Kedvencekből eltávolítás'
                            : 'Kedvencekhez adás',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: onToggleFavorite,
                    icon: Icon(
                      favorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 17,
                      color: favorite ? palette.accent : palette.muted,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Fájlműveletek',
                    padding: EdgeInsets.zero,
                    iconSize: 17,
                    icon: Icon(Icons.more_horiz_rounded, color: palette.muted),
                    onSelected: (value) {
                      switch (value) {
                        case 'rename':
                          onRename();
                        case 'download':
                          onDownload();
                        case 'delete':
                          onDelete();
                        case 'workspace':
                          onOpenFolderInEditor();
                      }
                    },
                    itemBuilder:
                        (context) => [
                          if (file.isFolder)
                            const PopupMenuItem(
                              value: 'workspace',
                              child: Text('Megnyitás szerkesztőben'),
                            ),
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Átnevezés'),
                          ),
                          if (!file.isFolder)
                            const PopupMenuItem(
                              value: 'download',
                              child: Text('Letöltés'),
                            ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Törlés'),
                          ),
                        ],
                  ),
                ],
              ),
              const Spacer(),
              Text(
                file.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                file.isFolder ? 'Mappa' : _formatDate(file.modified),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.muted, fontSize: 9),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SettingsPane extends StatelessWidget {
  const _SettingsPane({
    required this.palette,
    required this.selectedTheme,
    required this.page,
    required this.onPageChanged,
    required this.onThemeChanged,
    required this.wallpaperBytes,
    required this.onSelectWallpaper,
    required this.onResetWallpaper,
    required this.shortcuts,
    required this.onShortcutChanged,
    required this.superKey,
    required this.onSuperKeyChanged,
    required this.identity,
    required this.profile,
    required this.loadingProfile,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.downloadProfileImage,
    required this.onSelectProfileImage,
    required this.onResetProfileImage,
    required this.onChangeSharedPin,
    required this.onLock,
  });

  final DPalette palette;
  final PaletteChoice selectedTheme;
  final int page;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<PaletteChoice> onThemeChanged;
  final Uint8List? wallpaperBytes;
  final VoidCallback onSelectWallpaper;
  final VoidCallback onResetWallpaper;
  final Map<_ShortcutAction, String> shortcuts;
  final Future<bool> Function(_ShortcutAction action, String binding)
  onShortcutChanged;
  final String superKey;
  final Future<void> Function(String key) onSuperKeyChanged;
  final Map<String, dynamic> identity;
  final Map<String, dynamic> profile;
  final bool loadingProfile;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final Future<List<int>> Function(String fileId) downloadProfileImage;
  final VoidCallback onSelectProfileImage;
  final VoidCallback onResetProfileImage;
  final Future<void> Function(String currentPin, String newPin)
  onChangeSharedPin;
  final VoidCallback onLock;

  @override
  Widget build(BuildContext context) {
    final sections = [
      (
        page: 0,
        icon: Icons.palette_outlined,
        label: 'Megjelenés',
        terms: 'téma szín színek paletta háttér',
      ),
      (
        page: 1,
        icon: Icons.account_circle_outlined,
        label: 'Profil és biztonság',
        terms: 'profil kép avatar google fiók PIN jelszó zárolás',
      ),
      (
        page: 2,
        icon: Icons.keyboard_outlined,
        label: 'Billentyűparancsok',
        terms: 'billentyű gyorsbillentyű keyboard keybind shortcut vim',
      ),
      (
        page: 3,
        icon: Icons.info_outline_rounded,
        label: 'Névjegy',
        terms: 'verzió információ',
      ),
    ];
    final query = searchQuery.trim().toLowerCase();
    final visibleSections =
        query.isEmpty
            ? sections
            : sections
                .where(
                  (section) => '${section.label} ${section.terms}'
                      .toLowerCase()
                      .contains(query),
                )
                .toList();
    final activePage =
        visibleSections.any((section) => section.page == page)
            ? page
            : visibleSections.firstOrNull?.page ?? page;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 520;
        return Row(
          children: [
            SizedBox(
              width: compact ? 142 : 206,
              child: Padding(
                padding: EdgeInsets.fromLTRB(compact ? 6 : 10, 12, 6, 10),
                child: Column(
                  children: [
                    SizedBox(
                      height: 36,
                      child: TextField(
                        controller: searchController,
                        focusNode: searchFocusNode,
                        onChanged: onSearchChanged,
                        style: TextStyle(color: palette.ink, fontSize: 11),
                        decoration: InputDecoration(
                          hintText:
                              compact ? 'Keresés' : 'Beállítások keresése',
                          hintStyle: TextStyle(
                            color: palette.muted,
                            fontSize: 10,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: palette.muted,
                            size: 16,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 34,
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: palette.background,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final section in visibleSections)
                            _SettingsNavItem(
                              icon: section.icon,
                              label: section.label,
                              selected: activePage == section.page,
                              palette: palette,
                              onTap: () => onPageChanged(section.page),
                            ),
                          if (visibleSections.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                'Nincs találat',
                                style: TextStyle(
                                  color: palette.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            VerticalDivider(width: 1, color: palette.line),
            Expanded(
              child:
                  !visibleSections.any((section) => section.page == activePage)
                      ? Center(
                        child: Text(
                          'Nincs találat',
                          style: TextStyle(color: palette.muted, fontSize: 12),
                        ),
                      )
                      : activePage == 0
                      ? _AppearanceSettings(
                        palette: palette,
                        selectedTheme: selectedTheme,
                        onThemeChanged: onThemeChanged,
                        wallpaperBytes: wallpaperBytes,
                        onSelectWallpaper: onSelectWallpaper,
                        onResetWallpaper: onResetWallpaper,
                      )
                      : activePage == 1
                      ? _ProfileSettings(
                        palette: palette,
                        identity: identity,
                        profile: profile,
                        loading: loadingProfile,
                        downloadProfileImage: downloadProfileImage,
                        onSelectProfileImage: onSelectProfileImage,
                        onResetProfileImage: onResetProfileImage,
                        onChangeSharedPin: onChangeSharedPin,
                        onLock: onLock,
                      )
                      : activePage == 2
                      ? _KeyboardSettings(
                        palette: palette,
                        shortcuts: shortcuts,
                        onShortcutChanged: onShortcutChanged,
                        superKey: superKey,
                        onSuperKeyChanged: onSuperKeyChanged,
                      )
                      : _AboutSettings(palette: palette),
            ),
          ],
        );
      },
    );
  }
}

class _SettingsNavItem extends StatelessWidget {
  const _SettingsNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final DPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Material(
      color: selected ? palette.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 17,
                color: selected ? palette.accent : palette.muted,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? palette.ink : palette.muted,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _AppearanceSettings extends StatelessWidget {
  const _AppearanceSettings({
    required this.palette,
    required this.selectedTheme,
    required this.onThemeChanged,
    required this.wallpaperBytes,
    required this.onSelectWallpaper,
    required this.onResetWallpaper,
  });

  final DPalette palette;
  final PaletteChoice selectedTheme;
  final ValueChanged<PaletteChoice> onThemeChanged;
  final Uint8List? wallpaperBytes;
  final VoidCallback onSelectWallpaper;
  final VoidCallback onResetWallpaper;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      return SingleChildScrollView(
        padding: EdgeInsets.all(constraints.maxWidth < 420 ? 16 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Megjelenés',
              style: TextStyle(
                color: palette.ink,
                fontSize: 23,
                fontWeight: FontWeight.w600,
                letterSpacing: -.7,
              ),
            ),
            const SizedBox(height: 7),
            Text('Téma', style: TextStyle(color: palette.muted, fontSize: 11)),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final choice in PaletteChoice.values)
                  _ThemeCard(
                    choice: choice,
                    selected: choice == selectedTheme,
                    palette: palette,
                    onTap: () => onThemeChanged(choice),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            Text(
              'Háttérkép',
              style: TextStyle(
                color: palette.ink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 420),
              height: 126,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: palette.accentSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.line),
              ),
              child:
                  wallpaperBytes == null
                      ? Center(
                        child: Icon(
                          Icons.wallpaper_rounded,
                          size: 32,
                          color: palette.accent,
                        ),
                      )
                      : Image.memory(wallpaperBytes!, fit: BoxFit.cover),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onSelectWallpaper,
                  icon: const Icon(Icons.image_outlined, size: 17),
                  label: const Text('Kép kiválasztása'),
                ),
                if (wallpaperBytes != null)
                  TextButton(
                    onPressed: onResetWallpaper,
                    child: const Text('Eltávolítás'),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.choice,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final PaletteChoice choice;
  final bool selected;
  final DPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = DPalette.of(choice);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 138,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? palette.accent : palette.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 76,
              decoration: BoxDecoration(
                color: theme.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Container(
                  width: 88,
                  height: 42,
                  decoration: BoxDecoration(
                    color: theme.surface,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .1),
                        blurRadius: 9,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 22,
                      margin: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: theme.accent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              theme.name,
              style: TextStyle(
                color: palette.ink,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeyboardSettings extends StatelessWidget {
  const _KeyboardSettings({
    required this.palette,
    required this.shortcuts,
    required this.onShortcutChanged,
    required this.superKey,
    required this.onSuperKeyChanged,
  });

  final DPalette palette;
  final Map<_ShortcutAction, String> shortcuts;
  final Future<bool> Function(_ShortcutAction action, String binding)
  onShortcutChanged;
  final String superKey;
  final Future<void> Function(String key) onSuperKeyChanged;

  @override
  Widget build(BuildContext context) => _KeyboardSettingsContent(
    palette: palette,
    shortcuts: shortcuts,
    onShortcutChanged: onShortcutChanged,
    superKey: superKey,
    onSuperKeyChanged: onSuperKeyChanged,
  );
}

class _KeyboardSettingsContent extends StatefulWidget {
  const _KeyboardSettingsContent({
    required this.palette,
    required this.shortcuts,
    required this.onShortcutChanged,
    required this.superKey,
    required this.onSuperKeyChanged,
  });

  final DPalette palette;
  final Map<_ShortcutAction, String> shortcuts;
  final Future<bool> Function(_ShortcutAction action, String binding)
  onShortcutChanged;
  final String superKey;
  final Future<void> Function(String key) onSuperKeyChanged;

  @override
  State<_KeyboardSettingsContent> createState() =>
      _KeyboardSettingsContentState();
}

class _KeyboardSettingsContentState extends State<_KeyboardSettingsContent> {
  String _category = 'Rendszer';

  Future<void> _edit(_ShortcutAction action) async {
    final binding = await showDialog<String>(
      context: context,
      builder:
          (context) => _ShortcutBindingDialog(
            action: action,
            value: widget.shortcuts[action]!,
            defaultValue: _defaultShortcutBindings[action]!,
            superKey: widget.superKey,
          ),
    );
    if (binding != null) {
      await widget.onShortcutChanged(action, binding);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final categories =
        _ShortcutAction.values
            .map((action) => action.category)
            .toSet()
            .toList();
    final actions =
        _ShortcutAction.values
            .where((action) => action.category == _category)
            .toList();
    return Row(
      children: [
        SizedBox(
          width: 144,
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              for (final category in categories)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: _SettingsNavItem(
                    icon: switch (category) {
                      'Rendszer' => Icons.window_rounded,
                      'Fájlok' => Icons.folder_copy_outlined,
                      'Szerkesztő' => Icons.edit_note_rounded,
                      'TODO' => Icons.task_alt_rounded,
                      _ => Icons.tune_rounded,
                    },
                    label: category,
                    selected: _category == category,
                    palette: palette,
                    onTap: () => setState(() => _category = category),
                  ),
                ),
            ],
          ),
        ),
        VerticalDivider(width: 1, color: palette.line),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 19, 16, 20),
            children: [
              Text(
                _category,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              if (_category == 'Rendszer')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    color: palette.background,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Super módosító',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'A kiválasztott billentyű lesz a Super minden parancsban.',
                                  style: TextStyle(fontSize: 9),
                                ),
                              ],
                            ),
                          ),
                          _SuperModifierCapture(
                            value: widget.superKey,
                            onChanged: widget.onSuperKeyChanged,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              for (final action in actions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: palette.background,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => _edit(action),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                action.label,
                                style: TextStyle(
                                  color: palette.ink,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: palette.line),
                                ),
                                child: Text(
                                  _formatShortcut(widget.shortcuts[action]!),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.accent,
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SuperModifierCapture extends StatefulWidget {
  const _SuperModifierCapture({required this.value, required this.onChanged});

  final String value;
  final Future<void> Function(String key) onChanged;

  @override
  State<_SuperModifierCapture> createState() => _SuperModifierCaptureState();
}

class _SuperModifierCaptureState extends State<_SuperModifierCapture> {
  final _focusNode = FocusNode();
  bool _capturing = false;
  String? _error;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _capture(KeyEvent event) {
    if (!_capturing || event is! KeyDownEvent) return KeyEventResult.ignored;
    final modifier = switch (event.logicalKey) {
      LogicalKeyboardKey.metaLeft || LogicalKeyboardKey.metaRight => 'meta',
      LogicalKeyboardKey.controlLeft ||
      LogicalKeyboardKey.controlRight => 'ctrl',
      LogicalKeyboardKey.altLeft || LogicalKeyboardKey.altRight => 'alt',
      LogicalKeyboardKey.shiftLeft || LogicalKeyboardKey.shiftRight => 'shift',
      _ => null,
    };
    if (modifier == null) {
      setState(() {
        _error = 'Csak módosítóbillentyű választható.';
        _capturing = false;
      });
      return KeyEventResult.handled;
    }
    setState(() {
      _capturing = false;
      _error = null;
    });
    unawaited(widget.onChanged(modifier));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focusNode,
    onKeyEvent: (_, event) => _capture(event),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton.icon(
          key: const ValueKey('super-modifier'),
          onPressed: () {
            setState(() {
              _capturing = true;
              _error = null;
            });
            _focusNode.requestFocus();
          },
          icon: Icon(_capturing ? Icons.keyboard_alt_outlined : Icons.edit),
          label: Text(
            _capturing ? 'Nyomj gombot…' : _superModifierNames[widget.value]!,
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 10,
              ),
            ),
          ),
      ],
    ),
  );
}

class _ShortcutBindingDialog extends StatefulWidget {
  const _ShortcutBindingDialog({
    required this.action,
    required this.value,
    required this.defaultValue,
    required this.superKey,
  });

  final _ShortcutAction action;
  final String value;
  final String defaultValue;
  final String superKey;

  @override
  State<_ShortcutBindingDialog> createState() => _ShortcutBindingDialogState();
}

class _ShortcutBindingDialogState extends State<_ShortcutBindingDialog> {
  late final TextEditingController _manual;
  final _captureFocus = FocusNode();
  bool _capturing = false;
  String? _error;
  String? _captured;

  @override
  void initState() {
    super.initState();
    _manual = TextEditingController(text: _formatShortcut(widget.value));
  }

  @override
  void dispose() {
    _manual.dispose();
    _captureFocus.dispose();
    super.dispose();
  }

  KeyEventResult _captureKey(KeyEvent event) {
    if (!_capturing || event is! KeyDownEvent) return KeyEventResult.ignored;
    final key =
        _shortcutKeys.entries
            .where((entry) => entry.value.keyId == event.logicalKey.keyId)
            .firstOrNull;
    if (key == null) return KeyEventResult.handled;
    final modifiers = <String>[
      if (HardwareKeyboard.instance.isMetaPressed)
        widget.superKey == 'meta' ? 'super' : 'meta',
      if (HardwareKeyboard.instance.isControlPressed)
        widget.superKey == 'ctrl' ? 'super' : 'ctrl',
      if (HardwareKeyboard.instance.isAltPressed)
        widget.superKey == 'alt' ? 'super' : 'alt',
      if (HardwareKeyboard.instance.isShiftPressed)
        widget.superKey == 'shift' ? 'super' : 'shift',
    ];
    if (modifiers.isEmpty) {
      setState(() {
        _error = 'Válassz legalább egy módosítót.';
        _capturing = false;
      });
      return KeyEventResult.handled;
    }
    final binding = [...modifiers, key.key].join('+');
    setState(() {
      _captured = binding;
      _manual.text = _formatShortcut(binding);
      _error = null;
      _capturing = false;
    });
    return KeyEventResult.handled;
  }

  void _save() {
    final binding = _captured ?? _parseShortcutText(_manual.text);
    if (binding == null) {
      setState(() => _error = 'Adj meg egy érvényes billentyűkombinációt.');
      return;
    }
    Navigator.pop(context, binding);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.action.label),
    content: SizedBox(
      width: 360,
      child: Focus(
        focusNode: _captureFocus,
        onKeyEvent: (_, event) => _captureKey(event),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _manual,
              onChanged: (_) {
                _captured = null;
                _error = null;
              },
              decoration: const InputDecoration(
                labelText: 'Billentyűkombináció',
                hintText: 'Ctrl + Shift + S',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _capturing = true;
                  _captured = null;
                  _error = null;
                });
                _captureFocus.requestFocus();
              },
              icon: const Icon(Icons.keyboard_rounded),
              label: Text(
                _capturing ? 'Nyomj meg egy gombot…' : 'Billentyű rögzítése',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Mégse'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, widget.defaultValue),
        child: const Text('Alapérték'),
      ),
      FilledButton(onPressed: _save, child: const Text('Mentés')),
    ],
  );
}

String _formatShortcut(String binding) => binding
    .split('+')
    .map((part) {
      if (part == 'super') return 'Super';
      if (part == 'meta') return 'Meta';
      if (part == 'ctrl') return 'Ctrl';
      if (part == 'alt') return 'Alt';
      if (part == 'shift') return 'Shift';
      if (part == 'space') return 'Space';
      if (part == 'comma') return ',';
      if (part == 'period') return '.';
      if (part == 'minus') return '-';
      if (part == 'equal') return '=';
      if (part == 'bracketleft') return '[';
      if (part == 'bracketright') return ']';
      if (part == 'backslash') return '\\';
      if (part == 'semicolon') return ';';
      if (part == 'quote') return "'";
      if (part == 'backquote') return '`';
      if (part == 'slash') return '/';
      if (part == 'up') return '↑';
      if (part == 'down') return '↓';
      if (part == 'left') return '←';
      if (part == 'right') return '→';
      return part.toUpperCase();
    })
    .join(' + ');

String? _parseShortcutText(String input) {
  final parts =
      input
          .split('+')
          .map((part) => part.trim().toLowerCase())
          .where((part) => part.isNotEmpty)
          .toList();
  if (parts.length < 2) return null;
  final keyName = switch (parts.last) {
    'super' || 'win' || 'windows' || 'meta' => 'meta',
    'ctrl' || 'control' => 'ctrl',
    'alt' || 'option' => 'alt',
    'shift' => 'shift',
    'spacebar' => 'space',
    ' ' => 'space',
    '↑' || 'arrowup' => 'up',
    '↓' || 'arrowdown' => 'down',
    '←' || 'arrowleft' => 'left',
    '→' || 'arrowright' => 'right',
    ',' => 'comma',
    '.' => 'period',
    '-' => 'minus',
    '=' => 'equal',
    '[' => 'bracketleft',
    ']' => 'bracketright',
    '\\' => 'backslash',
    ';' => 'semicolon',
    "'" => 'quote',
    '`' => 'backquote',
    '/' => 'slash',
    _ => parts.last,
  };
  final modifiers = <String>[];
  for (final raw in parts.take(parts.length - 1)) {
    final modifier = switch (raw) {
      'super' => 'super',
      'win' || 'windows' || 'meta' => 'meta',
      'ctrl' || 'control' => 'ctrl',
      'alt' || 'option' => 'alt',
      'shift' => 'shift',
      _ => null,
    };
    if (modifier == null || modifiers.contains(modifier)) return null;
    modifiers.add(modifier);
  }
  if (modifiers.isEmpty || !_shortcutKeys.containsKey(keyName)) return null;
  const order = ['super', 'meta', 'ctrl', 'alt', 'shift'];
  modifiers.sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  return [...modifiers, keyName].join('+');
}

class _PinChangeData {
  const _PinChangeData(this.currentPin, this.newPin);

  final String currentPin;
  final String newPin;
}

class _PinChangeDialog extends StatefulWidget {
  const _PinChangeDialog();

  @override
  State<_PinChangeDialog> createState() => _PinChangeDialogState();
}

class _PinChangeDialogState extends State<_PinChangeDialog> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirmation = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    if (_current.text.isEmpty) {
      setState(() => _error = 'Add meg a jelenlegi PIN-kódot.');
    } else if (_new.text.length < 6 || !RegExp(r'^\d+$').hasMatch(_new.text)) {
      setState(() => _error = 'Az új PIN legalább 6 számjegyből álljon.');
    } else if (_new.text != _confirmation.text) {
      setState(() => _error = 'Az új PIN-kódok nem egyeznek.');
    } else if (_new.text == _current.text) {
      setState(() => _error = 'Az új PIN térjen el a jelenlegitől.');
    } else {
      Navigator.pop(context, _PinChangeData(_current.text, _new.text));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Közös PIN módosítása'),
    content: SizedBox(
      width: 340,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _current,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Jelenlegi PIN'),
          ),
          TextField(
            controller: _new,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Új PIN'),
          ),
          TextField(
            controller: _confirmation,
            obscureText: true,
            keyboardType: TextInputType.number,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(labelText: 'Új PIN újra'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Mégse'),
      ),
      FilledButton(onPressed: _submit, child: const Text('PIN frissítése')),
    ],
  );
}

class _ProfileAvatar extends StatefulWidget {
  const _ProfileAvatar({
    required this.palette,
    required this.fileId,
    required this.imageUrl,
    required this.download,
  });

  final DPalette palette;
  final String? fileId;
  final String? imageUrl;
  final Future<List<int>> Function(String fileId) download;

  @override
  State<_ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<_ProfileAvatar> {
  Future<List<int>>? _image;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(covariant _ProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileId != widget.fileId) _loadImage();
  }

  void _loadImage() {
    final id = widget.fileId;
    _image = id == null ? null : widget.download(id);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.fileId != null) {
      return FutureBuilder<List<int>>(
        future: _image,
        builder: (context, snapshot) {
          final ImageProvider<Object>? image =
              snapshot.hasData
                  ? MemoryImage(Uint8List.fromList(snapshot.data!))
                  : widget.imageUrl == null
                  ? null
                  : NetworkImage(widget.imageUrl!);
          return CircleAvatar(
            radius: 32,
            backgroundColor: widget.palette.accentSoft,
            backgroundImage: image,
            child:
                image == null
                    ? Icon(
                      Icons.person_outline_rounded,
                      color: widget.palette.accent,
                      size: 30,
                    )
                    : null,
          );
        },
      );
    }
    return CircleAvatar(
      radius: 32,
      backgroundColor: widget.palette.accentSoft,
      backgroundImage:
          widget.imageUrl == null ? null : NetworkImage(widget.imageUrl!),
      child:
          widget.imageUrl == null
              ? Icon(
                Icons.person_outline_rounded,
                color: widget.palette.accent,
                size: 30,
              )
              : null,
    );
  }
}

class _ProfileSettings extends StatelessWidget {
  const _ProfileSettings({
    required this.palette,
    required this.identity,
    required this.profile,
    required this.loading,
    required this.downloadProfileImage,
    required this.onSelectProfileImage,
    required this.onResetProfileImage,
    required this.onChangeSharedPin,
    required this.onLock,
  });

  final DPalette palette;
  final Map<String, dynamic> identity;
  final Map<String, dynamic> profile;
  final bool loading;
  final Future<List<int>> Function(String fileId) downloadProfileImage;
  final VoidCallback onSelectProfileImage;
  final VoidCallback onResetProfileImage;
  final Future<void> Function(String currentPin, String newPin)
  onChangeSharedPin;
  final VoidCallback onLock;

  Future<void> _showChangePinDialog(BuildContext context) async {
    final result = await showDialog<_PinChangeData>(
      context: context,
      builder: (context) => const _PinChangeDialog(),
    );
    if (result != null) {
      await onChangeSharedPin(result.currentPin, result.newPin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = identity['name'] as String? ?? 'Google-fiók';
    final email = identity['email'] as String? ?? '';
    final avatarUrl =
        profile['profileImageUrl'] as String? ?? identity['picture'] as String?;
    final avatarId = profile['profileImageFileId'] as String?;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Profil',
            style: TextStyle(
              color: palette.ink,
              fontSize: 23,
              fontWeight: FontWeight.w600,
              letterSpacing: -.7,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              _ProfileAvatar(
                palette: palette,
                fileId: avatarId,
                imageUrl: avatarUrl,
                download: downloadProfileImage,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        color: palette.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        style: TextStyle(color: palette.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: loading ? null : onSelectProfileImage,
            icon:
                loading
                    ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.image_outlined, size: 18),
            label: Text(
              profile['profileImageFileId'] == null
                  ? 'Profilkép beállítása'
                  : 'Profilkép cseréje',
            ),
          ),
          if (profile['profileImageFileId'] != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: loading ? null : onResetProfileImage,
              child: const Text('Google-profilkép visszaállítása'),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'A kép és a beállítások a Drive D_profile mappájába kerülnek.',
            style: TextStyle(color: palette.muted, fontSize: 11, height: 1.5),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: loading ? null : () => _showChangePinDialog(context),
            icon: const Icon(Icons.password_rounded, size: 18),
            label: const Text('Közös PIN módosítása'),
          ),
          const SizedBox(height: 7),
          Text(
            'A PIN minden eszközön közös. Módosítás után más eszközökön '
            'újra be kell jelentkezni a Google-fiókkal.',
            style: TextStyle(color: palette.muted, fontSize: 11, height: 1.5),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: onLock,
            icon: const Icon(Icons.lock_outline_rounded, size: 18),
            label: const Text('D zárolása'),
          ),
        ],
      ),
    );
  }
}

class _AboutSettings extends StatelessWidget {
  const _AboutSettings({required this.palette});

  final DPalette palette;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 62,
          height: 62,
          decoration: BoxDecoration(
            color: palette.accentSoft,
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: Text(
            'D',
            style: TextStyle(
              color: palette.accent,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -3,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'D Workspace',
          style: TextStyle(
            color: palette.ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        Text('0.1.0', style: TextStyle(color: palette.muted, fontSize: 11)),
      ],
    ),
  );
}

class _EditorPane extends StatefulWidget {
  const _EditorPane({
    required this.window,
    required this.files,
    required this.palette,
    required this.compact,
    required this.busy,
    required this.onChange,
    required this.onSave,
    required this.onClose,
    required this.onOpenFiles,
    required this.onOpenWorkspaceEntry,
    super.key,
  });

  final _OSWindow window;
  final List<WorkspaceFile> files;
  final DPalette palette;
  final bool compact;
  final bool busy;
  final void Function(String name, String content) onChange;
  final Future<bool> Function() onSave;
  final VoidCallback onClose;
  final VoidCallback onOpenFiles;
  final ValueChanged<WorkspaceFile> onOpenWorkspaceEntry;

  @override
  State<_EditorPane> createState() => _EditorPaneState();
}

class _EditorPaneState extends State<_EditorPane> {
  late final TextEditingController _name;
  late bool _showExplorer;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.window.name);
    _showExplorer = widget.window.workspace && !widget.compact;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<String> _runEditorCommand(String command) async {
    switch (command) {
      case ':w':
        return await widget.onSave() ? 'Mentve.' : 'A mentés nem sikerült.';
      case ':wq':
        if (await widget.onSave()) {
          widget.onClose();
          return 'Mentve és bezárva.';
        }
        return 'A mentés nem sikerült.';
      case ':q':
        if (widget.window.dirty) {
          return 'Nem mentett módosítások: használd a :q! parancsot.';
        }
        widget.onClose();
        return 'Bezárás.';
      case ':q!':
        widget.onClose();
        return 'Módosítások eldobva.';
      default:
        return 'Ismeretlen parancs: $command';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
          child: Row(
            children: [
              IconButton(
                tooltip: _showExplorer ? 'Explorer elrejtése' : 'Explorer',
                onPressed: () => setState(() => _showExplorer = !_showExplorer),
                icon: Icon(
                  Icons.account_tree_outlined,
                  color: _showExplorer ? palette.accent : palette.muted,
                  size: 19,
                ),
              ),
              IconButton(
                tooltip: 'Fájlok',
                onPressed: widget.onOpenFiles,
                icon: Icon(
                  Icons.folder_open_rounded,
                  color: palette.muted,
                  size: 19,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  controller: _name,
                  onChanged:
                      (value) => widget.onChange(value, widget.window.content),
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    suffixIcon:
                        widget.window.dirty
                            ? Icon(Icons.circle, color: palette.accent, size: 8)
                            : null,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              FilledButton(
                onPressed: widget.busy ? null : widget.onSave,
                style: FilledButton.styleFrom(
                  backgroundColor: palette.accent,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 36),
                ),
                child:
                    widget.busy
                        ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Text('Mentés', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: palette.line),
        Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: palette.background,
            border: Border(bottom: BorderSide(color: palette.line)),
          ),
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              Icon(Icons.description_outlined, size: 14, color: palette.accent),
              const SizedBox(width: 8),
              Text(
                _name.text,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'D / ${_name.text}',
                style: TextStyle(color: palette.muted, fontSize: 9),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: [
              if (_showExplorer && !widget.compact)
                SizedBox(
                  width: 184,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.background,
                      border: Border(right: BorderSide(color: palette.line)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(13, 12, 8, 8),
                          child: Text(
                            'EXPLORER',
                            style: TextStyle(
                              color: palette.muted,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .9,
                            ),
                          ),
                        ),
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            children: [
                              for (final file in widget.files)
                                InkWell(
                                  onTap:
                                      () => widget.onOpenWorkspaceEntry(file),
                                  borderRadius: BorderRadius.circular(7),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          file.isFolder
                                              ? Icons.folder_outlined
                                              : Icons.description_outlined,
                                          size: 15,
                                          color:
                                              file.isFolder
                                                  ? palette.accent
                                                  : palette.muted,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            file.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: palette.ink,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: NovidentTextEditor(
                  text: widget.window.content,
                  textColor: palette.ink,
                  accentColor: palette.accent,
                  backgroundColor: palette.surface,
                  mobile: widget.compact,
                  onChanged: (value) => widget.onChange(_name.text, value),
                  onCommand: _runEditorCommand,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DesktopShortcut extends StatelessWidget {
  const _DesktopShortcut({
    required this.icon,
    required this.label,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final DPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 88,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Column(
          children: [
            Container(
              width: 49,
              height: 49,
              decoration: BoxDecoration(
                color: palette.surface.withValues(alpha: .54),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.white.withValues(alpha: .48)),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: palette.accent, size: 25),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.dark ? Colors.white : const Color(0xFF283330),
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({
    required this.icon,
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final DPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: SizedBox(
        width: 45,
        height: 45,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: palette.accent, size: 23),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: selected ? 13 : 4,
              height: 3,
              decoration: BoxDecoration(
                color: selected ? palette.accent : palette.muted,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PaneIconButton extends StatelessWidget {
  const _PaneIconButton({
    required this.icon,
    required this.tooltip,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final DPalette palette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    visualDensity: VisualDensity.compact,
    icon: Icon(
      icon,
      size: 19,
      color: onTap == null ? palette.line : palette.muted,
    ),
  );
}

class _OSStatusCard extends StatelessWidget {
  const _OSStatusCard({
    required this.message,
    required this.palette,
    required this.progress,
    this.onClose,
    this.activity = false,
    super.key,
  });

  final String message;
  final DPalette palette;
  final double? progress;
  final VoidCallback? onClose;
  final bool activity;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: palette.surface.withValues(alpha: .96),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: palette.line.withValues(alpha: .75)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .10),
          blurRadius: 18,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
          child: Row(
            children: [
              Icon(
                activity
                    ? Icons.sync_rounded
                    : Icons.check_circle_outline_rounded,
                size: 17,
                color: palette.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.ink, fontSize: 11),
                ),
              ),
              if (onClose != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 30,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onClose,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: palette.muted,
                  ),
                ),
            ],
          ),
        ),
        LinearProgressIndicator(
          minHeight: 2,
          value: progress,
          color: palette.accent,
          backgroundColor: palette.accentSoft,
        ),
      ],
    ),
  );
}

class _ErrorToast extends StatelessWidget {
  const _ErrorToast({
    required this.message,
    required this.palette,
    required this.onCopy,
    required this.onClose,
  });

  final String message;
  final DPalette palette;
  final VoidCallback onCopy;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
    color: palette.surface,
    elevation: 12,
    borderRadius: BorderRadius.circular(13),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: palette.accent, size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: SelectableText(
              message,
              maxLines: 2,
              style: TextStyle(color: palette.ink, fontSize: 10, height: 1.3),
            ),
          ),
          IconButton(
            tooltip: 'Hiba másolása',
            visualDensity: VisualDensity.compact,
            onPressed: onCopy,
            icon: Icon(Icons.copy_rounded, size: 16, color: palette.muted),
          ),
          IconButton(
            tooltip: 'Bezárás',
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: Icon(Icons.close_rounded, size: 17, color: palette.muted),
          ),
        ],
      ),
    ),
  );
}

class _OpenTextFile {
  _OpenTextFile({
    required this.id,
    required this.name,
    required this.content,
    required this.modified,
    this.isNew = false,
  });

  final String id;
  String name;
  String content;
  DateTime modified;
  bool isNew;
  bool dirty = false;
}

class DWorkspace extends StatefulWidget {
  const DWorkspace({
    required this.storage,
    required this.palette,
    required this.paletteChoice,
    required this.onPaletteChanged,
    super.key,
  });

  final WorkspaceStorage storage;
  final DPalette palette;
  final PaletteChoice paletteChoice;
  final ValueChanged<PaletteChoice> onPaletteChanged;

  @override
  State<DWorkspace> createState() => _DWorkspaceState();
}

class _DWorkspaceState extends State<DWorkspace> {
  final _files = <WorkspaceFile>[];
  final _tabs = <_OpenTextFile>[];
  WorkspaceLocation? _location;
  _OpenTextFile? _activeFile;
  bool _loading = true;
  bool _choosingFolder = false;
  bool _saving = false;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _restoreWorkspace();
  }

  Future<void> _restoreWorkspace() async {
    try {
      final location = await widget.storage.restoreLocation();
      if (location != null) {
        final files = await widget.storage.listTextFiles(location);
        if (!mounted) return;
        setState(() {
          _location = location;
          _files
            ..clear()
            ..addAll(files);
          _loading = false;
        });
        return;
      }
    } catch (error) {
      if (mounted) setState(() => _error = _storageError(error));
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _chooseFolder() async {
    if (_choosingFolder) return;
    setState(() {
      _choosingFolder = true;
      _error = null;
    });
    try {
      final location = await widget.storage.chooseLocation();
      if (location == null) return;
      await widget.storage.saveLocation(location);
      final files = await widget.storage.listTextFiles(location);
      if (!mounted) return;
      setState(() {
        _location = location;
        _files
          ..clear()
          ..addAll(files);
        _tabs.clear();
        _activeFile = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _storageError(error));
    } finally {
      if (mounted) setState(() => _choosingFolder = false);
    }
  }

  Future<void> _refreshFiles() async {
    final location = _location;
    if (location == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await widget.storage.listTextFiles(location);
      if (!mounted) return;
      setState(() {
        _files
          ..clear()
          ..addAll(files);
      });
    } catch (error) {
      if (mounted) setState(() => _error = _storageError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFile(WorkspaceFile file) async {
    final existing = _tabs.where((tab) => tab.id == file.id).firstOrNull;
    if (existing != null) {
      setState(() => _activeFile = existing);
      return;
    }
    final location = _location;
    if (location == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final content = await widget.storage.readTextFile(location, file);
      if (!mounted) return;
      final tab = _OpenTextFile(
        id: file.id,
        name: file.name,
        content: content,
        modified: file.modified,
      );
      setState(() {
        _tabs.add(tab);
        _activeFile = tab;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _storageError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _newFile() {
    if (_location == null) {
      _chooseFolder();
      return;
    }
    final file = _OpenTextFile(
      id: 'new-${DateTime.now().microsecondsSinceEpoch}',
      name: 'Új szöveg.txt',
      content: '',
      modified: DateTime.now(),
      isNew: true,
    );
    setState(() {
      _tabs.add(file);
      _activeFile = file;
    });
  }

  Future<void> _saveFile(_OpenTextFile file) async {
    final location = _location;
    if (location == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.storage.saveTextFile(
        location,
        fileId: file.isNew ? null : file.id,
        name: file.name,
        content: file.content,
      );
      final files = await widget.storage.listTextFiles(location);
      if (!mounted) return;
      setState(() {
        file
          ..name = saved.name
          ..modified = saved.modified
          ..dirty = false
          ..isNew = false;
        _files
          ..clear()
          ..addAll(files);
        if (file.id != saved.id) {
          final index = _tabs.indexOf(file);
          if (index >= 0) {
            _tabs[index] = _OpenTextFile(
              id: saved.id,
              name: saved.name,
              content: file.content,
              modified: saved.modified,
            );
            _activeFile = _tabs[index];
          }
        }
      });
      _showMessage('Elmentve.');
    } catch (error) {
      if (mounted) setState(() => _error = _storageError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _disconnectDrive() async {
    try {
      await widget.storage.signOut();
      if (!mounted) return;
      setState(() {
        _location = null;
        _files.clear();
        _tabs.clear();
        _activeFile = null;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _storageError(error));
    }
  }

  void _closeTab(_OpenTextFile file) {
    setState(() {
      _tabs.remove(file);
      if (identical(_activeFile, file)) {
        _activeFile = _tabs.isEmpty ? null : _tabs.last;
      }
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyError() async {
    final error = _error;
    if (error == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: error));
      if (mounted) _showMessage('Hibaüzenet kimásolva.');
    } catch (error) {
      if (mounted) {
        _showMessage('Nem sikerült a hibaüzenetet másolni: $error');
      }
    }
  }

  String _storageError(Object error) {
    if (error is WorkspaceStorageException) return error.message;
    if (error is FileSystemException) {
      return error.message.isEmpty
          ? 'A fájlművelet nem sikerült.'
          : error.message;
    }
    return 'Nem sikerült csatlakozni a Google Drive-hoz: $error';
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _header(
                  palette: palette,
                  paletteChoice: widget.paletteChoice,
                  location: _location,
                  choosingFolder: _choosingFolder,
                  onChooseFolder: _chooseFolder,
                  onDisconnect: _disconnectDrive,
                  onPaletteChanged: widget.onPaletteChanged,
                  onNewFile: _newFile,
                ),
                if (_location == null) _storageNotice(palette, compact),
                if (_error != null) _errorNotice(palette),
                if (_tabs.isNotEmpty) _tabBar(palette, compact),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child:
                        _activeFile != null
                            ? _editor(palette, compact, _activeFile!)
                            : _fileBrowser(palette, compact),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _storageNotice(DPalette palette, bool compact) => Padding(
    padding: EdgeInsets.fromLTRB(compact ? 20 : 32, 4, compact ? 20 : 32, 16),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: palette.accent, size: 19),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'A fájlok mentéséhez csatlakozz a Google Drive-hoz. '
              'A D saját mappát hoz létre a Drive-ban a szövegeidnek.',
              style: TextStyle(color: palette.ink, fontSize: 11, height: 1.55),
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 12),
            TextButton(
              onPressed: _choosingFolder ? null : _chooseFolder,
              child: const Text('Google Drive csatlakoztatása'),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _errorNotice(DPalette palette) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline_rounded,
                color: palette.accent,
                size: 17,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectableText(
                  _error!,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: _copyError,
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Hiba másolása'),
              ),
              TextButton(
                onPressed: _chooseFolder,
                child: const Text('Újrapróbálom'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _fileBrowser(DPalette palette, bool compact) {
    final files =
        _files
            .where(
              (file) => file.name.toLowerCase().contains(_query.toLowerCase()),
            )
            .toList();
    return Padding(
      key: const ValueKey('file-browser'),
      padding: EdgeInsets.fromLTRB(
        compact ? 20 : 42,
        18,
        compact ? 20 : 42,
        24,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _location == null
                              ? 'SZEMÉLYES MUNKATÉR'
                              : 'A TE MAPPÁD',
                          style: TextStyle(
                            color: palette.accent,
                            fontSize: 9,
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Szövegek',
                          style: TextStyle(
                            color: palette.ink,
                            fontSize: compact ? 27 : 32,
                            fontWeight: FontWeight.w400,
                            letterSpacing: -1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_location != null && !compact)
                    SizedBox(
                      width: 220,
                      height: 38,
                      child: TextField(
                        onChanged: (value) => setState(() => _query = value),
                        style: TextStyle(color: palette.ink, fontSize: 12),
                        decoration: InputDecoration(
                          hintText: 'Keresés a szövegfájlok között',
                          hintStyle: TextStyle(
                            color: palette.muted,
                            fontSize: 11,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: palette.muted,
                            size: 17,
                          ),
                          filled: true,
                          fillColor: palette.surface,
                          contentPadding: EdgeInsets.zero,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(7),
                            borderSide: BorderSide(color: palette.line),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(7),
                            borderSide: BorderSide(color: palette.line),
                          ),
                        ),
                      ),
                    ),
                  if (_location != null) ...[
                    const SizedBox(width: 9),
                    _SmallIconButton(
                      palette: palette,
                      icon: Icons.refresh_rounded,
                      tooltip: 'Frissítés',
                      onPressed: _loading ? null : _refreshFiles,
                    ),
                    const SizedBox(width: 7),
                    _SmallIconButton(
                      palette: palette,
                      icon: Icons.add_rounded,
                      tooltip: 'Új szöveg',
                      filled: true,
                      onPressed: _newFile,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 23),
              if (_location == null)
                Expanded(child: _welcome(palette, compact))
              else if (_loading)
                const Expanded(
                  child: Center(
                    child: SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (files.isEmpty)
                Expanded(child: _emptyFiles(palette))
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: files.length,
                    separatorBuilder:
                        (_, __) => Divider(height: 1, color: palette.line),
                    itemBuilder:
                        (context, index) => _FileRow(
                          file: files[index],
                          palette: palette,
                          onOpen: () => _openFile(files[index]),
                        ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _welcome(DPalette palette, bool compact) => Center(
    child: SingleChildScrollView(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.folder_open_outlined, size: 31, color: palette.accent),
            const SizedBox(height: 19),
            Text(
              'Csatlakozz a Google Drive-hoz.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.ink,
                fontSize: 21,
                fontWeight: FontWeight.w400,
                letterSpacing: -.5,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              'A D a fájlokat közvetlenül a Google Drive-ban tárolja, '
              'és minden eszközön ugyanazt a D mappát használja.',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.muted, fontSize: 12, height: 1.7),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _choosingFolder ? null : _chooseFolder,
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 19,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              child:
                  _choosingFolder
                      ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Text('Belépés Google-fiókkal'),
            ),
            if (!compact) ...[
              const SizedBox(height: 13),
              Text(
                'A Google belépés biztonságos rendszerablakban nyílik meg.',
                style: TextStyle(color: palette.muted, fontSize: 10),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _emptyFiles(DPalette palette) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _query.isEmpty ? 'Még nincs itt szöveg.' : 'Nincs ilyen fájl.',
          style: TextStyle(color: palette.ink, fontSize: 15),
        ),
        const SizedBox(height: 7),
        Text(
          _query.isEmpty
              ? 'Hozz létre egy új .txt fájlt a kezdéshez.'
              : 'Próbálj más keresőszót.',
          style: TextStyle(color: palette.muted, fontSize: 11),
        ),
        if (_query.isEmpty) ...[
          const SizedBox(height: 17),
          TextButton.icon(
            onPressed: _newFile,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Új szöveg'),
          ),
        ],
      ],
    ),
  );

  Widget _editor(DPalette palette, bool compact, _OpenTextFile file) =>
      _TextEditor(
        key: ValueKey('editor-${file.id}'),
        file: file,
        palette: palette,
        compact: compact,
        saving: _saving,
        onChanged:
            (content) => setState(() {
              file
                ..content = content
                ..dirty = true;
            }),
        onNameChanged: (name) => setState(() => file.name = name),
        onSave: () => _saveFile(file),
      );

  Widget _tabBar(DPalette palette, bool compact) => SizedBox(
    height: 42,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: compact ? 18 : 42),
      children: [
        for (final file in _tabs)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _DocumentTab(
              file: file,
              selected: identical(file, _activeFile),
              palette: palette,
              onTap: () => setState(() => _activeFile = file),
              onClose: () => _closeTab(file),
            ),
          ),
      ],
    ),
  );

  Widget _header({
    required DPalette palette,
    required PaletteChoice paletteChoice,
    required WorkspaceLocation? location,
    required bool choosingFolder,
    required VoidCallback onChooseFolder,
    required VoidCallback onDisconnect,
    required ValueChanged<PaletteChoice> onPaletteChanged,
    required VoidCallback onNewFile,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 14, 22, 14),
    child: Row(
      children: [
        Text(
          'D',
          style: TextStyle(
            color: palette.ink,
            fontSize: 23,
            height: 1,
            fontWeight: FontWeight.w600,
            letterSpacing: -1.7,
          ),
        ),
        const SizedBox(width: 13),
        Container(width: 1, height: 22, color: palette.line),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            onTap: choosingFolder ? null : onChooseFolder,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_done_outlined,
                    size: 16,
                    color: palette.accent,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      location == null
                          ? 'Google Drive csatlakoztatása'
                          : 'Google Drive csatlakoztatva',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.muted, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _PaletteMenu(
          palette: palette,
          selected: paletteChoice,
          onChanged: onPaletteChanged,
        ),
        const SizedBox(width: 6),
        if (location != null) ...[
          _SmallIconButton(
            palette: palette,
            icon: Icons.logout_rounded,
            tooltip: 'Leválasztás a Google Drive-ról',
            onPressed: onDisconnect,
          ),
          const SizedBox(width: 6),
        ],
        _SmallIconButton(
          palette: palette,
          icon: Icons.add_rounded,
          tooltip: 'Új szöveg',
          filled: true,
          onPressed: onNewFile,
        ),
      ],
    ),
  );
}

class _TextEditor extends StatefulWidget {
  const _TextEditor({
    required this.file,
    required this.palette,
    required this.compact,
    required this.saving,
    required this.onChanged,
    required this.onNameChanged,
    required this.onSave,
    super.key,
  });

  final _OpenTextFile file;
  final DPalette palette;
  final bool compact;
  final bool saving;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onNameChanged;
  final VoidCallback onSave;

  @override
  State<_TextEditor> createState() => _TextEditorState();
}

class _TextEditorState extends State<_TextEditor> {
  late final TextEditingController _contentController;
  late final TextEditingController _nameController;
  late final FocusNode _nameFocus;

  @override
  void initState() {
    super.initState();
    _contentController = TextEditingController(text: widget.file.content);
    _nameController = TextEditingController(text: widget.file.name);
    _nameFocus = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _TextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.id != widget.file.id) {
      _contentController.text = widget.file.content;
      _nameController.text = widget.file.name;
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    _nameController.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return Padding(
      key: const ValueKey('text-editor'),
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 18 : 52,
        21,
        widget.compact ? 18 : 52,
        22,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      focusNode: _nameFocus,
                      onChanged: widget.onNameChanged,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 9),
                      ),
                    ),
                  ),
                  if (widget.file.dirty)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Text(
                        'Nem mentett',
                        style: TextStyle(color: palette.muted, fontSize: 10),
                      ),
                    ),
                  FilledButton(
                    onPressed: widget.saving ? null : widget.onSave,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.accent,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                    child:
                        widget.saving
                            ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Text(
                              'Mentés',
                              style: TextStyle(fontSize: 11),
                            ),
                  ),
                ],
              ),
              Divider(height: 1, color: palette.line),
              Expanded(
                child: TextField(
                  controller: _contentController,
                  onChanged: widget.onChanged,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: 14,
                    height: 1.75,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Írj valamit…',
                    hintStyle: TextStyle(
                      color: palette.muted.withValues(alpha: .7),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 19),
                  ),
                ),
              ),
              Divider(height: 1, color: palette.line),
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Row(
                  children: [
                    Text(
                      '${_contentController.text.length} karakter',
                      style: TextStyle(color: palette.muted, fontSize: 10),
                    ),
                    const Spacer(),
                    Text(
                      '.txt',
                      style: TextStyle(color: palette.muted, fontSize: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.file,
    required this.palette,
    required this.onOpen,
  });

  final WorkspaceFile file;
  final DPalette palette;
  final VoidCallback onOpen;

  Future<void> _showContextMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        globalPosition.dx,
        globalPosition.dy,
      ),
      items: const [
        PopupMenuItem(
          value: 'open',
          child: Text('Megnyitás szövegszerkesztővel'),
        ),
      ],
    );
    if (selected == 'open') onOpen();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onSecondaryTapUp:
        (details) => _showContextMenu(context, details.globalPosition),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      child: Row(
        children: [
          Icon(Icons.description_outlined, color: palette.accent, size: 18),
          const SizedBox(width: 13),
          Expanded(
            child: Text(
              file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.ink,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _formatDate(file.modified),
            style: TextStyle(color: palette.muted, fontSize: 10),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: palette.muted, size: 17),
        ],
      ),
    ),
  );
}

class _DocumentTab extends StatelessWidget {
  const _DocumentTab({
    required this.file,
    required this.selected,
    required this.palette,
    required this.onTap,
    required this.onClose,
  });

  final _OpenTextFile file;
  final bool selected;
  final DPalette palette;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 150),
    decoration: BoxDecoration(
      color: selected ? palette.surface : Colors.transparent,
      border: Border(
        bottom: BorderSide(
          color: selected ? palette.accent : Colors.transparent,
          width: 1.5,
        ),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 5, 9),
            child: Row(
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? palette.ink : palette.muted,
                    fontSize: 10,
                  ),
                ),
                if (file.dirty)
                  Padding(
                    padding: const EdgeInsets.only(left: 5),
                    child: Icon(Icons.circle, size: 5, color: palette.accent),
                  ),
              ],
            ),
          ),
        ),
        InkWell(
          onTap: onClose,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(Icons.close_rounded, size: 12, color: palette.muted),
          ),
        ),
      ],
    ),
  );
}

class _SmallIconButton extends StatelessWidget {
  const _SmallIconButton({
    required this.palette,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
  });

  final DPalette palette;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: filled ? palette.accent : palette.surface,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            border: Border.all(color: filled ? palette.accent : palette.line),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(
            icon,
            size: 17,
            color:
                filled ? Theme.of(context).colorScheme.onPrimary : palette.ink,
          ),
        ),
      ),
    ),
  );
}

class _PaletteMenu extends StatelessWidget {
  const _PaletteMenu({
    required this.palette,
    required this.selected,
    required this.onChanged,
  });

  final DPalette palette;
  final PaletteChoice selected;
  final ValueChanged<PaletteChoice> onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<PaletteChoice>(
    tooltip: 'Színpaletta',
    initialValue: selected,
    onSelected: onChanged,
    color: palette.surface,
    itemBuilder:
        (context) => [
          for (final choice in PaletteChoice.values)
            PopupMenuItem(value: choice, child: Text(DPalette.of(choice).name)),
        ],
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: palette.accent,
          shape: BoxShape.circle,
          border: Border.all(color: palette.line),
        ),
      ),
    ),
  );
}

String _formatDate(DateTime date) {
  final now = DateTime.now();
  if (date.year == now.year && date.month == now.month && date.day == now.day) {
    return 'Ma';
  }
  if (date.year == now.year) {
    return '${date.month}.${date.day}.';
  }
  return '${date.year}.${date.month}.${date.day}.';
}
