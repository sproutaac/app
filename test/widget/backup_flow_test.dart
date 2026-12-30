// backup_flow_test.dart — #18: the caregiver screens for backup and restore
//
// Platform files are faked (FakeBackupFiles); the backup itself runs for real
// against in-memory databases. Real async work (Drift, file writes) runs in
// tester.runAsync so FakeAsync doesn't stall it.

import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/main.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/onboarding/steps/step_welcome.dart';
import 'package:sprout_aac/screens/backup/backup_flow.dart';
import 'package:sprout_aac/screens/editor/editor_screen.dart';
import 'package:sprout_aac/screens/home/profile_selection_screen.dart';
import 'package:sprout_aac/services/backup_service.dart';
import 'package:sprout_aac/services/symbol_service.dart';

import '../helpers/test_helpers.dart';

class FakeBackupFiles implements BackupFiles {
  Uint8List? exported;
  String? exportedName;
  Uint8List? toPick;
  bool cancelExport = false;

  @override
  Future<bool> export(Uint8List bytes, String fileName, Rect? origin) async {
    if (cancelExport) return false;
    exported = bytes;
    exportedName = fileName;
    return true;
  }

  @override
  Future<Uint8List?> pick() async => toPick;
}

void main() {
  late AppDatabase db;
  late MockSymbolService symbols;
  late FakeBackupFiles files;
  late Directory tmp;
  late ChildProfile profile;
  late Board board;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('sprout-flow-test');
    db = makeTestDb();
    symbols = MockSymbolService();
    stubSymbolService(symbols);
    files = FakeBackupFiles();
    mockSecureStorage(storedPin: '1234');

    final pid = await db.insertProfile(ChildProfilesCompanion.insert(name: 'Alex'));
    final bid = await db.insertBoard(BoardsCompanion.insert(
      childId: pid,
      name: 'Home',
      isHomeBoard: const Value(true),
    ));
    await db.upsertCell(BoardCellsCompanion.insert(
        boardId: bid, rowIndex: 0, colIndex: 1, label: 'more'));
    profile = (await db.getAllProfiles()).first;
    board = (await db.select(db.boards).get()).first;
  });

  tearDown(() async {
    clearSecureStorageMock();
    await db.close();
    tmp.deleteSync(recursive: true);
  });

  List<Override> overrides(AppDatabase forDb) => [
        dbProvider.overrideWithValue(forDb),
        symbolServiceProvider.overrideWithValue(symbols),
        backupFilesProvider.overrideWithValue(files),
        backupServiceProvider.overrideWithValue(
            BackupService(forDb, imagesDir: () async => tmp)),
      ];

  /// Lets real async work finish, then draws the result.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Lets snack bars time out and Drift streams close, so no timer outlives
  /// the test.
  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    // Unmount here so Drift's stream-close timer fires inside the test
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  /// Opens Edit Mode from a root route and enters the PIN.
  Future<void> openEditor(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: overrides(db),
      child: MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                ctx,
                MaterialPageRoute(
                    builder: (_) => EditorScreen(board: board, profile: profile)),
              ),
              child: const Text('root'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('root'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), '1234');
    await tester.pump();
    await tester.tap(find.text('Unlock'));
    await settle(tester);
  }

  Future<void> choose(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('More options'));
    await tester.pump(); // the menu ignores taps until it has opened
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(item));
    await settle(tester);
  }

  testWidgets('Edit Mode shows the reminder until the first backup',
      (tester) async {
    await openEditor(tester);
    expect(find.textContaining('Nothing is backed up yet'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Back up'));
    await settle(tester);

    expect(files.exportedName, startsWith('Sprout backup '));
    expect(files.exportedName, endsWith('.sprout'));
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    expect(prefs.getString(lastBackupKey), isNotNull);
    expect(find.textContaining('Nothing is backed up yet'), findsNothing);
    expect(find.textContaining('Backup saved'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a cancelled share leaves the reminder up', (tester) async {
    files.cancelExport = true;
    await openEditor(tester);
    await choose(tester, 'Back up everything');
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    expect(prefs.getString(lastBackupKey), isNull);
    expect(find.textContaining('Nothing is backed up yet'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('no reminder once a backup exists', (tester) async {
    SharedPreferences.setMockInitialValues(
        {lastBackupKey: '2026-12-01T00:00:00.000Z'});
    await openEditor(tester);
    expect(find.textContaining('Nothing is backed up yet'), findsNothing);
    await finish(tester);
  });

  testWidgets('restore previews the backup, confirms Replace, then goes home',
      (tester) async {
    // The backup comes from another device with a different child
    files.toPick = await tester.runAsync(() async {
      final other = makeTestDb();
      final sam =
          await other.insertProfile(ChildProfilesCompanion.insert(name: 'Sam'));
      await other
          .insertBoard(BoardsCompanion.insert(childId: sam, name: 'Sam home'));
      final bytes =
          await BackupService(other, imagesDir: () async => tmp).createBackup();
      await other.close();
      return bytes;
    });

    await openEditor(tester);
    await choose(tester, 'Restore from a backup');

    expect(find.text('Restore this backup?'), findsOneWidget);
    expect(find.textContaining('1 profile: Sam'), findsOneWidget);
    expect(find.textContaining('1 board, 0 buttons'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Replace everything on this device?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Replace').last);
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('root'), findsOneWidget, reason: 'back to the first route');
    final names = await tester.runAsync(() async =>
        (await db.getAllProfiles()).map((p) => p.name).toList());
    expect(names, ['Sam']);
    await finish(tester);
  });

  testWidgets('a bad file is explained and changes nothing', (tester) async {
    files.toPick = Uint8List.fromList([1, 2, 3]);
    await openEditor(tester);
    await choose(tester, 'Restore from a backup');
    expect(find.textContaining("isn't a Sprout backup"), findsOneWidget);
    final names = await tester.runAsync(() async =>
        (await db.getAllProfiles()).map((p) => p.name).toList());
    expect(names, ['Alex']);
    await finish(tester);
  });

  testWidgets('cancelling the replace confirmation keeps everything',
      (tester) async {
    files.toPick = await tester.runAsync(
        () => BackupService(db, imagesDir: () async => tmp).createBackup());
    await openEditor(tester);
    await choose(tester, 'Restore from a backup');
    await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
    await settle(tester);
    expect(find.text('EDIT MODE'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('Edit Mode menu turns word predictions on and off (#19)',
      (tester) async {
    await openEditor(tester);
    Future<bool> stored() async => (await tester.runAsync(() async =>
        (await db.getAllProfiles()).first.showPredictions))!;

    expect(await stored(), isFalse);
    await choose(tester, 'Word predictions for Alex');
    expect(await stored(), isTrue);

    // The menu shows it checked now; choosing it again turns it off
    await tester.tap(find.byTooltip('More options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final item = tester.widget<CheckedPopupMenuItem<String>>(
        find.byType(CheckedPopupMenuItem<String>));
    expect(item.checked, isTrue);
    await tester.tap(find.text('Word predictions for Alex'));
    await settle(tester);
    expect(await stored(), isFalse);
    await finish(tester);
  });

  testWidgets('a new device restores from the welcome screen', (tester) async {
    files.toPick = await tester.runAsync(
        () => BackupService(db, imagesDir: () async => tmp).createBackup());
    final fresh = makeTestDb();

    await tester.pumpWidget(ProviderScope(
      overrides: overrides(fresh),
      child: MaterialApp(home: Scaffold(body: StepWelcome(onNext: () {}))),
    ));
    await tester.tap(find.text('Restore from a backup'));
    await settle(tester);

    // Nothing here to keep, so one Restore button and no Replace/Add choice
    expect(find.widgetWithText(FilledButton, 'Restore'), findsOneWidget);
    expect(find.text('Add'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
    await settle(tester);

    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    expect(prefs.getBool('onboarding_complete'), isTrue);
    final names = await tester.runAsync(() async =>
        (await fresh.getAllProfiles()).map((p) => p.name).toList());
    expect(names, ['Alex']);
    await tester.runAsync(fresh.close);
  });

  testWidgets('adding a profile from home can restore a backup alongside (#50)',
      (tester) async {
    files.toPick = await tester.runAsync(
        () => BackupService(db, imagesDir: () async => tmp).createBackup());
    final other = makeTestDb();
    await tester.runAsync(() =>
        other.insertProfile(ChildProfilesCompanion.insert(name: 'Sam')));

    await tester.pumpWidget(ProviderScope(
      overrides: overrides(other),
      child: const MaterialApp(home: ProfileSelectionScreen()),
    ));
    await settle(tester);
    // Add Child opens setup (#53); its Welcome screen has the restore
    await tester.tap(find.text('Add Child'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(StepWelcome), findsOneWidget);
    await tester.tap(find.text('Restore from a backup'));
    await settle(tester);

    // Profiles are already here, so it offers Add alongside or Replace
    expect(find.text('Restore this backup?'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await settle(tester);

    final names = await tester.runAsync(() async =>
        (await other.getAllProfiles()).map((p) => p.name).toList()..sort());
    expect(names, ['Alex', 'Sam']);
    expect(find.text('Backup restored.'), findsOneWidget);
    // Back on the home screen, not left in setup
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(StepWelcome), findsNothing);
    await finish(tester);
    await tester.runAsync(other.close);
  });
}
