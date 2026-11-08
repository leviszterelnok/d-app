import 'package:d_app/main.dart';
import 'package:d_app/workspace_storage.dart';
import 'package:d_app/todo_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:d_app/workspace_todo.dart';

class _EmptyWorkspaceStorage implements WorkspaceStorage {
  String? cachedTheme;
  Map<String, dynamic> savedAppData = {};

  @override
  Map<String, dynamic> get signedInIdentity => const {};

  @override
  Future<String?> loadCachedTheme() async => cachedTheme;

  @override
  Future<void> saveCachedTheme(String theme) async {
    cachedTheme = theme;
  }

  @override
  Future<Map<String, dynamic>> loadAppData(WorkspaceLocation location) async =>
      Map<String, dynamic>.from(savedAppData);

  @override
  Future<void> saveAppData(
    WorkspaceLocation location,
    Map<String, dynamic> appData,
  ) async {
    savedAppData = Map<String, dynamic>.from(appData);
  }

  @override
  Future<void> saveProfile(
    WorkspaceLocation location,
    Map<String, dynamic> profile,
  ) async {}

  @override
  Future<bool> hasSavedSession() async => false;

  @override
  Future<WorkspaceLocation?> restoreLocation() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailingWorkspaceStorage implements WorkspaceStorage {
  @override
  Future<String?> loadCachedTheme() async => null;

  @override
  Future<bool> hasSavedSession() async => true;

  @override
  Future<WorkspaceLocation> unlockSession(String pin) async {
    throw const WorkspaceStorageException('A PIN-kód nem megfelelő.');
  }

  @override
  Future<WorkspaceLocation?> restoreLocation() async {
    throw const WorkspaceStorageException('OAuth client_secret is missing.');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ConnectedWorkspaceStorage extends _EmptyWorkspaceStorage {
  @override
  Future<WorkspaceLocation?> chooseLocation() async =>
      const WorkspaceLocation(value: 'workspace');

  @override
  Future<void> saveLocation(WorkspaceLocation location) async {}

  @override
  Future<List<WorkspaceFile>> listFiles(
    WorkspaceLocation location, {
    String? parentId,
  }) async => [];
}

class _PinFlowWorkspaceStorage extends _EmptyWorkspaceStorage {
  _PinFlowWorkspaceStorage({required this.sharedPin});

  bool sharedPin;
  String? establishedPin;
  String? savedPin;

  @override
  Future<WorkspaceLocation?> chooseLocation() async =>
      const WorkspaceLocation(value: 'workspace');

  @override
  Future<void> saveLocation(WorkspaceLocation location) async {}

  @override
  Future<bool> hasSharedPin(WorkspaceLocation location) async => sharedPin;

  @override
  Future<void> establishSharedPin(
    WorkspaceLocation location,
    String pin,
  ) async {
    establishedPin = pin;
    sharedPin = true;
  }

  @override
  Future<void> saveSessionWithPin(String pin) async {
    savedPin = pin;
  }

  @override
  Future<Map<String, dynamic>> loadProfile(WorkspaceLocation location) async =>
      {
        'theme': 'sage',
        'recentFiles': <Object?>[],
        'favoriteFiles': <Object?>[],
      };
}

class _ProfileWorkspaceStorage extends _ConnectedWorkspaceStorage {
  Map<String, dynamic>? savedProfile;

  @override
  Future<WorkspaceLocation?> restoreLocation() async =>
      const WorkspaceLocation(value: 'workspace');

  @override
  Future<void> saveProfile(
    WorkspaceLocation location,
    Map<String, dynamic> profile,
  ) async {
    savedProfile = Map<String, dynamic>.from(profile);
  }
}

Widget _shell(
  WorkspaceStorage storage, {
  Map<String, dynamic> cloudProfile = const {},
  VoidCallback? onLock,
}) => MaterialApp(
  home: DDesktopShell(
    storage: storage,
    cloudProfile: cloudProfile,
    palette: DPalette.of(PaletteChoice.porcelain),
    paletteChoice: PaletteChoice.porcelain,
    onPaletteChanged: (_) {},
    onLock: onLock ?? () {},
  ),
);

void main() {
  test('each palette produces a matching material theme', () {
    expect(PaletteChoice.values.length, greaterThanOrEqualTo(8));
    for (final choice in PaletteChoice.values) {
      final palette = DPalette.of(choice);
      final theme = palette.toTheme();

      expect(
        theme.brightness,
        palette.dark ? Brightness.dark : Brightness.light,
      );
      expect(theme.scaffoldBackgroundColor, palette.background);
      expect(theme.colorScheme.primary, palette.accent);
    }
  });

  testWidgets('first launch asks for Google sign-in', (tester) async {
    await tester.pumpWidget(DApp(storage: _EmptyWorkspaceStorage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Folytatás Google-fiókkal'), findsOneWidget);
    expect(find.text('Saját tér. Minden eszközödön.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second device uses the existing shared PIN', (tester) async {
    final storage = _PinFlowWorkspaceStorage(sharedPin: true);
    await tester.pumpWidget(DApp(storage: storage));
    await tester.pump();
    await tester.ensureVisible(find.text('Folytatás Google-fiókkal'));
    await tester.tap(find.text('Folytatás Google-fiókkal'));
    await tester.pumpAndSettle();

    expect(find.text('Add meg a közös PIN-t'), findsOneWidget);
    final theme =
        tester.widget<MaterialApp>(find.byType(MaterialApp).first).theme;
    expect(
      theme?.scaffoldBackgroundColor,
      DPalette.of(PaletteChoice.sage).background,
    );
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '246810');
    await tester.tap(find.text('Feloldás'));
    await tester.pumpAndSettle();

    expect(storage.establishedPin, '246810');
    expect(storage.savedPin, '246810');
    expect(find.text('Fájlok'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('workspace fits a phone viewport', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell(_EmptyWorkspaceStorage()));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Fájlok'), findsOneWidget);
    expect(find.text('Beállítások'), findsOneWidget);
    expect(find.text('Indító'), findsNothing);
    await tester.tap(find.text('Fájlok'));
    await tester.pumpAndSettle();
    expect(find.text('Csatlakozás'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey(0))).height, 844);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile launcher opens by swiping down from the home top', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell(_ConnectedWorkspaceStorage()));
    final gesture = await tester.startGesture(const Offset(190, 40));
    await gesture.moveBy(const Offset(0, 110));
    await gesture.up();
    await tester.pumpAndSettle();

    final sheet = find.byKey(const ValueKey('mobile-launcher-sheet'));
    expect(sheet, findsOneWidget);
    expect(find.text('Keresés'), findsOneWidget);
    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Fájlok')).last,
    );
    await tester.pumpAndSettle();

    expect(sheet, findsNothing);
    expect(find.byKey(const ValueKey(0)), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey(0))).height, 844);
    expect(find.text('Indító'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('incorrect PIN displays an authentication error', (tester) async {
    await tester.pumpWidget(DApp(storage: _FailingWorkspaceStorage()));
    await tester.pumpAndSettle();

    expect(find.text('Feloldás'), findsOneWidget);
    await tester.tap(find.text('Feloldás'));
    await tester.pumpAndSettle();
    expect(find.text('A PIN-kód nem megfelelő.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings is a separate app with theme choices', (tester) async {
    await tester.pumpWidget(_shell(_EmptyWorkspaceStorage()));
    await tester.tap(find.text('Beállítások'));
    await tester.pumpAndSettle();

    expect(find.text('Megjelenés'), findsWidgets);
    expect(find.text('Névjegy'), findsOneWidget);
    expect(find.text('Grafit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop editor uses Vim but mobile editor uses direct typing', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(_ConnectedWorkspaceStorage()));
    await tester.tap(find.text('Szövegszerkesztő').first);
    await tester.pumpAndSettle();

    expect(find.text('EXPLORER'), findsNothing);
    expect(find.text('NORMAL'), findsOneWidget);
    expect(find.byIcon(Icons.terminal_rounded), findsOneWidget);
    expect(find.text('Új szöveg.txt'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pumpAndSettle();
    expect(find.text('INSERT'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('NORMAL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile editor does not show Vim mode or command hints', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell(_ConnectedWorkspaceStorage()));
    await tester.tap(find.text('Szövegszerkesztő').first);
    await tester.pumpAndSettle();

    expect(find.text('NORMAL'), findsNothing);
    expect(find.text('CONSOLE'), findsNothing);
    expect(find.byIcon(Icons.terminal_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Super+Space opens the searchable app launcher', (tester) async {
    await tester.pumpWidget(_shell(_EmptyWorkspaceStorage()));
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();

    expect(find.text('Alkalmazás keresése'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'TODO');
    await tester.pumpAndSettle();
    expect(find.text('TODO'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('launcher locks the workspace on desktop', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var locked = false;

    await tester.pumpWidget(
      _shell(_EmptyWorkspaceStorage(), onLock: () => locked = true),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zárolás'));
    await tester.pumpAndSettle();

    expect(locked, isTrue);
    expect(find.text('Alkalmazás keresése'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile launcher locks the workspace', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var locked = false;

    await tester.pumpWidget(
      _shell(_EmptyWorkspaceStorage(), onLock: () => locked = true),
    );
    final gesture = await tester.startGesture(const Offset(190, 40));
    await gesture.moveBy(const Offset(0, 110));
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mobile-launcher-lock')));
    await tester.pumpAndSettle();

    expect(locked, isTrue);
    expect(find.byKey(const ValueKey('mobile-launcher-sheet')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TODO app shows task, calendar and reminder controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell(_EmptyWorkspaceStorage()));
    await tester.tap(find.text('TODO').first);
    await tester.pumpAndSettle();

    expect(find.text('Összes'), findsWidgets);
    expect(find.text('Naptár'), findsOneWidget);
    await tester.tap(find.text('Új feladat'));
    await tester.pumpAndSettle();
    expect(find.text('Prioritás'), findsOneWidget);
    expect(find.text('Határidő'), findsOneWidget);
    expect(find.text('Értesítés'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick TODO action from the launcher saves to appdata', (
    tester,
  ) async {
    final storage = _ProfileWorkspaceStorage();
    await tester.pumpWidget(_shell(storage));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gyors feladat'));
    await tester.pumpAndSettle();

    expect(find.text('Prioritás'), findsOneWidget);
    expect(find.text('Határidő'), findsOneWidget);
    expect(find.text('Értesítés'), findsOneWidget);
    final titleField =
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(TextField),
            )
            .first;
    await tester.enterText(titleField, 'Review release');
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Mentés'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Mentés'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    final todos = storage.savedAppData['todos'] as List<Object?>?;
    expect(todos, hasLength(1));
    expect((todos!.single as Map)['title'], 'Review release');
    expect((todos.single as Map)['priority'], TodoPriority.normal.name);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop window title bar moves the window', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell(_ConnectedWorkspaceStorage()));
    await tester.tap(find.text('Fájlok').first);
    await tester.pumpAndSettle();

    final window = find.byKey(const ValueKey(0));
    final title =
        find.descendant(of: window, matching: find.text('Fájlok')).first;
    final before = tester.getTopLeft(window);
    await tester.drag(title, const Offset(120, 70));
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(window);

    expect(after.dx, greaterThan(before.dx + 50));
    expect(after.dy, greaterThan(before.dy + 30));
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop window can be resized from its lower corner', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell(_ConnectedWorkspaceStorage()));
    await tester.tap(find.text('Fájlok').first);
    await tester.pumpAndSettle();

    final window = find.byKey(const ValueKey(0));
    final before = tester.getSize(window);
    await tester.drag(
      find.byKey(const ValueKey('resize-bottom-right')),
      const Offset(80, 60),
    );
    await tester.pumpAndSettle();

    final after = tester.getSize(window);
    expect(after.width, greaterThan(before.width));
    expect(after.height, greaterThan(before.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('all desktop window corners resize both dimensions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_shell(_ConnectedWorkspaceStorage()));
    await tester.tap(find.text('Fájlok').first);
    await tester.pumpAndSettle();

    final window = find.byKey(const ValueKey(0));
    final corners = <(String, Offset)>[
      ('resize-top-left', const Offset(-24, -18)),
      ('resize-top-right', const Offset(24, -18)),
      ('resize-bottom-left', const Offset(-24, 18)),
      ('resize-bottom-right', const Offset(24, 18)),
    ];
    for (final (corner, drag) in corners) {
      final before = tester.getSize(window);
      await tester.drag(find.byKey(ValueKey(corner)), drag);
      await tester.pumpAndSettle();
      final after = tester.getSize(window);
      expect(after.width, greaterThan(before.width));
      expect(after.height, greaterThan(before.height));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('TODO creation defaults to all tasks and normal priority', (
    tester,
  ) async {
    List<WorkspaceTodo> savedTasks = [];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodoWorkspace(
            tasks: const [],
            onChanged: (tasks) => savedTasks = tasks,
          ),
        ),
      ),
    );

    expect(find.text('Összes'), findsWidgets);
    expect(find.text('Ma'), findsNothing);
    expect(find.text('Bejövő'), findsNothing);

    await tester.tap(find.text('Új feladat'));
    await tester.pumpAndSettle();
    final titleField =
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(TextField),
            )
            .first;
    await tester.enterText(titleField, 'Új tesztfeladat');
    await tester.pump();

    expect(find.text('Normál'), findsOneWidget);
    final saveButton = find.widgetWithText(FilledButton, 'Mentés');
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNotNull);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(savedTasks, hasLength(1));
    expect(savedTasks.single.title, 'Új tesztfeladat');
    expect(savedTasks.single.priority, TodoPriority.normal);
    expect(tester.takeException(), isNull);
  });

  testWidgets('file manager exposes recent and favorites tabs', (tester) async {
    await tester.pumpWidget(_shell(_ConnectedWorkspaceStorage()));
    await tester.tap(find.text('Fájlok').first);
    await tester.pumpAndSettle();

    expect(find.text('Legutóbbi'), findsOneWidget);
    expect(find.text('Kedvencek'), findsOneWidget);
    await tester.tap(find.text('Legutóbbi'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard shortcuts can be changed in Settings', (tester) async {
    await tester.pumpWidget(_shell(_EmptyWorkspaceStorage()));
    await tester.tap(find.text('Beállítások').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Billentyűparancsok').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Szerkesztő').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Super + S'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Billentyű rögzítése'));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mentés'));
    await tester.pumpAndSettle();

    expect(find.text('Ctrl + Alt + 1'), findsOneWidget);
    expect(find.text('Vim:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Super modifier can be remapped to Ctrl', (tester) async {
    var locked = false;
    await tester.pumpWidget(
      _shell(_EmptyWorkspaceStorage(), onLock: () => locked = true),
    );
    await tester.tap(find.text('Beállítások').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Billentyűparancsok').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('super-modifier')));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).last, const Offset(0, -420));
    await tester.pumpAndSettle();
    final lockShortcut = find.text('Super + L');
    expect(lockShortcut, findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(locked, isTrue);

    locked = false;
    await tester.drag(find.byType(ListView).last, const Offset(0, 420));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('super-modifier')));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -420));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(locked, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings search finds the keyboard shortcuts section', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(_EmptyWorkspaceStorage()));
    await tester.tap(find.text('Beállítások').first);
    await tester.pumpAndSettle();

    final settingsSearch = find.byType(TextField).first;
    await tester.enterText(settingsSearch, 'keyboard');
    await tester.pumpAndSettle();

    expect(find.text('Billentyűparancsok'), findsWidgets);
    await tester.tap(find.text('Szerkesztő').first);
    await tester.pumpAndSettle();
    expect(find.text('Super + S'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app launching is in the launcher, not shortcut categories', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(_EmptyWorkspaceStorage()));
    await tester.pump();

    await tester.tap(find.text('Beállítások').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Billentyűparancsok').first);
    await tester.pumpAndSettle();
    expect(find.text('Alkalmazásindító'), findsOneWidget);
    expect(find.text('Ctrl + Alt + F'), findsNothing);
    expect(find.text('Ctrl + Alt + T'), findsNothing);
    expect(find.text('Ctrl + ,'), findsNothing);

    await tester.tap(find.text('Alkalmazásindító'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Billentyű rögzítése'));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mentés'));
    await tester.pumpAndSettle();
    expect(find.text('Super + Space'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(1)), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(find.text('Gyors feladat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('TODO task JSON round-trips optional properties', () {
    final createdAt = DateTime(2026, 3, 10, 9);
    final task = WorkspaceTodo(
      id: 'todo-1',
      title: 'Review',
      notes: 'Check the release',
      category: 'Work',
      priority: TodoPriority.urgent,
      createdAt: createdAt,
      dueAt: createdAt.add(const Duration(days: 1)),
      reminderOffsetsMinutes: const [60, 5, 1440],
      reminderAt: createdAt.add(const Duration(hours: 2)),
    );

    expect(WorkspaceTodo.fromJson(task.toJson())?.toJson(), task.toJson());

    final legacyTask = WorkspaceTodo.fromJson({
      'id': 'legacy',
      'title': 'Legacy task',
      'createdAt': createdAt.toIso8601String(),
    });
    expect(legacyTask?.reminderOffsetsMinutes, [60, 5]);
  });

  test('text editor accepts non-binary files regardless of extension', () {
    WorkspaceFile file(String name, String mimeType) => WorkspaceFile(
      id: name,
      name: name,
      modified: DateTime(2026),
      mimeType: mimeType,
    );

    expect(file('notes.txt', 'text/plain').isText, isTrue);
    expect(file('notes.md', 'text/markdown').isText, isTrue);
    expect(file('settings.json', 'application/json').isText, isTrue);
    expect(file('unknown', 'application/octet-stream').isText, isTrue);
    expect(file('vector.svg', 'image/svg+xml').isText, isTrue);
    expect(file('image.png', 'image/png').isText, isFalse);
    expect(file('archive.zip', 'application/zip').isText, isFalse);
    expect(file('document', 'application/pdf').isText, isFalse);
  });
}
