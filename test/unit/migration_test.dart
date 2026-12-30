// migration_test.dart — schema upgrades keep a family's data
//
// v0.1.x installs have a schema version 1 database. Version 2 (#19) adds
// ChildProfiles.showPredictions; version 3 (#46) adds pendingFavorites.
// These build real older files, open them with the current app, and check
// the columns arrive with their defaults and nothing else changes.

import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/models/database.dart';

void main() {
  late Directory tmp;
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() => tmp = Directory.systemTemp.createTempSync('sprout-migration'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('v1 → v2 adds showPredictions (off) and keeps every row', () async {
    final file = File('${tmp.path}/app.sqlite');

    // Make the database at the current version, fill it, then turn it back
    // into a v1 file: drop the v2 and v3 columns and reset user_version
    var db = AppDatabase.forTesting(NativeDatabase(file));
    final pid = await db.insertProfile(ChildProfilesCompanion.insert(
        name: 'Alex', scanSpeedMs: const Value(2000)));
    final bid = await db.insertBoard(BoardsCompanion.insert(
        childId: pid, name: 'Home', isHomeBoard: const Value(true)));
    await db.upsertCell(BoardCellsCompanion.insert(
        boardId: bid,
        rowIndex: 2,
        colIndex: 1,
        label: 'more',
        // As v0.1.x setup stored it: white text on the light green
        backgroundColor: const Value('#7CB342'),
        textColor: const Value('#FFFFFF')));
    await db.updatePredictionWeight(pid, 'more', 'go');
    await db.customStatement(
        'ALTER TABLE child_profiles DROP COLUMN show_predictions');
    await db.customStatement(
        'ALTER TABLE child_profiles DROP COLUMN pending_favorites');
    await db.customStatement('PRAGMA user_version = 1');
    await db.close();

    db = AppDatabase.forTesting(NativeDatabase(file));
    final profile = (await db.getAllProfiles()).single;
    expect(profile.name, 'Alex');
    expect(profile.scanSpeedMs, 2000);
    expect(profile.showPredictions, isFalse);
    expect(profile.pendingFavorites, isNull);
    final cell = (await db.getCellsForBoard(bid)).single;
    expect((cell.rowIndex, cell.colIndex, cell.label), (2, 1, 'more'));
    expect(cell.backgroundColor, '#7CB342');
    expect(cell.textColor, '#1C1C1A', reason: 'readable text stored (#51)');
    expect(await db.getPredictions(pid, 'more'), ['go']);

    // And the new setting works on the upgraded file
    await db.setShowPredictions(pid, true);
    expect((await db.getAllProfiles()).single.showPredictions, isTrue);
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 3);
    await db.close();
  });

  test('v2 → v3 adds pendingFavorites (empty) and keeps every row', () async {
    final file = File('${tmp.path}/app.sqlite');
    var db = AppDatabase.forTesting(NativeDatabase(file));
    final pid = await db.insertProfile(ChildProfilesCompanion.insert(
        name: 'Sam', showPredictions: const Value(true)));
    final bid = await db.insertBoard(BoardsCompanion.insert(
        childId: pid, name: 'Home', isHomeBoard: const Value(true)));
    await db.upsertCell(BoardCellsCompanion.insert(
        boardId: bid, rowIndex: 0, colIndex: 0, label: 'want'));
    await db.customStatement(
        'ALTER TABLE child_profiles DROP COLUMN pending_favorites');
    await db.customStatement('PRAGMA user_version = 2');
    await db.close();

    db = AppDatabase.forTesting(NativeDatabase(file));
    final profile = (await db.getAllProfiles()).single;
    expect(profile.name, 'Sam');
    expect(profile.showPredictions, isTrue);
    expect(profile.pendingFavorites, isNull);
    expect((await db.getCellsForBoard(bid)).single.label, 'want');
    await db.setPendingFavorites(pid, '[]');
    expect((await db.getAllProfiles()).single.pendingFavorites, '[]');
    await db.close();
  });
}
