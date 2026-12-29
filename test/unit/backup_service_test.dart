// backup_service_test.dart — #18 local backup and restore
//
// "Done when: a backup made on one device restores fully on another,
// including cell positions; round-trip tests cover every table."
// Each test fills one database (device A), backs it up, and restores into a
// second (device B).

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/constants/app_info.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/services/backup_service.dart';

import '../helpers/test_helpers.dart';

late Directory tmp;

BackupService serviceFor(AppDatabase db, String name) => BackupService(db,
    imagesDir: () async => Directory('${tmp.path}/$name'));

/// Device A: two children, linked boards, a photo cell, taps and predictions.
Future<({int alex, int home, int food})> seed(AppDatabase db) async {
  final alex = await db.insertProfile(ChildProfilesCompanion.insert(
    name: 'Alex',
    gridColumns: const Value(4),
    gridRows: const Value(4),
    voiceIdentifier: const Value('en-US-voice'),
    voiceRate: const Value(0.4),
    voicePitch: const Value(1.2),
    accessMethod: const Value('switch_single'),
    scanSpeedMs: const Value(2000),
    showPredictions: const Value(true),
    avatarPath: Value((File('${tmp.path}/alex.png')
          ..writeAsBytesSync([9, 9, 9]))
        .path),
  ));
  await db.insertProfile(ChildProfilesCompanion.insert(name: 'Sam'));

  final home = await db.insertBoard(BoardsCompanion.insert(
    childId: alex,
    name: 'Home',
    isHomeBoard: const Value(true),
    gridColumns: const Value(4),
    gridRows: const Value(4),
  ));
  final food = await db.insertBoard(BoardsCompanion.insert(
    childId: alex,
    name: 'Food',
    gridColumns: const Value(3),
    gridRows: const Value(2),
    backgroundColor: const Value('#FFF8E1'),
  ));

  final photo = File('${tmp.path}/dog.jpg')
    ..writeAsBytesSync(List.generate(64, (i) => i));

  final want = await db.upsertCell(BoardCellsCompanion.insert(
    boardId: home,
    rowIndex: 1,
    colIndex: 2,
    label: 'want',
    symbolUrl: const Value('https://static.arasaac.org/pictograms/5441/5441_500.png'),
    backgroundColor: const Value('#16A34A'),
    speakText: const Value('I want'),
  ));
  await db.upsertCell(BoardCellsCompanion.insert(
    boardId: home,
    rowIndex: 3,
    colIndex: 3,
    label: 'food',
    actionType: const Value('navigate'),
    targetBoardId: Value(food),
  ));
  await db.upsertCell(BoardCellsCompanion.insert(
    boardId: home,
    rowIndex: 0,
    colIndex: 0,
    label: 'Biscuit',
    customImagePath: Value(photo.path),
    isVisible: const Value(false),
  ));
  final apple = await db.upsertCell(BoardCellsCompanion.insert(
    boardId: food,
    rowIndex: 0,
    colIndex: 1,
    label: 'apple',
    fontSize: const Value(20),
  ));
  await db.upsertCell(BoardCellsCompanion.insert(
    boardId: food,
    rowIndex: 1,
    colIndex: 2,
    label: 'back',
    actionType: const Value('back'),
  ));

  await db.recordTap(alex, want, 'want');
  await db.recordTap(alex, apple, 'apple');
  await db.updatePredictionWeight(alex, 'want', 'apple');
  await db.updatePredictionWeight(alex, 'want', 'apple');
  return (alex: alex, home: home, food: food);
}

/// Every row of every table, as JSON, with local file paths taken out.
Future<Map<String, List<Map<String, dynamic>>>> dump(AppDatabase db) async {
  Map<String, dynamic> noPath(Map<String, dynamic> m) =>
      {...m}..remove('customImagePath')..remove('avatarPath');
  return {
    'profiles': [
      for (final r in await db.select(db.childProfiles).get()) noPath(r.toJson())
    ],
    'boards': [for (final r in await db.select(db.boards).get()) r.toJson()],
    'cells': [
      for (final r in await db.select(db.boardCells).get()) noPath(r.toJson())
    ],
    'usage': [for (final r in await db.select(db.usageEvents).get()) r.toJson()],
    'weights': [
      for (final r in await db.select(db.predictionWeights).get()) r.toJson()
    ],
  };
}

Uint8List zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((name, text) {
    final bytes = utf8.encode(text);
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}

void main() {
  late AppDatabase a;
  late AppDatabase b;

  // Two "devices" at once is the point here
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sprout-backup-test');
    a = makeTestDb();
    b = makeTestDb();
  });

  tearDown(() async {
    await a.close();
    await b.close();
    tmp.deleteSync(recursive: true);
  });

  group('replace', () {
    test('restores every table exactly, ids and positions included', () async {
      await seed(a);
      final bytes = await serviceFor(a, 'a').createBackup();

      final svc = serviceFor(b, 'b');
      await svc.restore(svc.read(bytes), RestoreMode.replace);

      expect(await dump(b), await dump(a));
      final cells = await b.select(b.boardCells).get();
      final want = cells.firstWhere((c) => c.label == 'want');
      expect((want.rowIndex, want.colIndex), (1, 2));
    });

    test('brings back profile photos (#43)', () async {
      await seed(a);
      final svc = serviceFor(b, 'b');
      await svc.restore(
          svc.read(await serviceFor(a, 'a').createBackup()), RestoreMode.replace);
      final alex = (await b.getAllProfiles()).firstWhere((p) => p.name == 'Alex');
      expect(alex.avatarPath, startsWith('${tmp.path}/b/'));
      expect(File(alex.avatarPath!).readAsBytesSync(), [9, 9, 9]);
    });

    test('brings back photos with the same bytes, at a new local path',
        () async {
      await seed(a);
      final svc = serviceFor(b, 'b');
      await svc.restore(
          svc.read(await serviceFor(a, 'a').createBackup()), RestoreMode.replace);

      final cell = (await b.select(b.boardCells).get())
          .firstWhere((c) => c.label == 'Biscuit');
      expect(cell.customImagePath, startsWith('${tmp.path}/b/'));
      expect(File(cell.customImagePath!).readAsBytesSync(),
          List.generate(64, (i) => i));
    });

    test('deletes what was on the device before', () async {
      await seed(a);
      await b.insertProfile(ChildProfilesCompanion.insert(name: 'Old'));
      final svc = serviceFor(b, 'b');
      await svc.restore(
          svc.read(await serviceFor(a, 'a').createBackup()), RestoreMode.replace);

      final names = (await b.getAllProfiles()).map((p) => p.name);
      expect(names, unorderedEquals(['Alex', 'Sam']));
    });

    test('an empty device backs up and restores to empty', () async {
      final svc = serviceFor(b, 'b');
      final backup = svc.read(await serviceFor(a, 'a').createBackup());
      expect(backup.profiles, isEmpty);
      await svc.restore(backup, RestoreMode.replace);
      expect(await b.getAllProfiles(), isEmpty);
    });
  });

  group('add', () {
    test('keeps existing profiles and remaps every id', () async {
      final ids = await seed(a);
      // Device B already has an Alex, which takes the low ids
      final otherAlex =
          await b.insertProfile(ChildProfilesCompanion.insert(name: 'Alex'));
      await b.insertBoard(BoardsCompanion.insert(childId: otherAlex, name: 'Mine'));

      final svc = serviceFor(b, 'b');
      await svc.restore(
          svc.read(await serviceFor(a, 'a').createBackup()), RestoreMode.add);

      final profiles = await b.getAllProfiles();
      expect(profiles.map((p) => p.name),
          unorderedEquals(['Alex', 'Alex (restored)', 'Sam']));
      final restored = profiles.firstWhere((p) => p.name == 'Alex (restored)');
      expect(restored.id, isNot(ids.alex));
      expect(restored.scanSpeedMs, 2000);
      expect(restored.showPredictions, isTrue);

      final boards = await b.select(b.boards).get();
      final home = boards.firstWhere((x) => x.name == 'Home');
      final food = boards.firstWhere((x) => x.name == 'Food');
      expect(home.childId, restored.id);

      final cells = await b.getCellsForBoard(home.id);
      final link = cells.firstWhere((c) => c.label == 'food');
      expect(link.targetBoardId, food.id, reason: 'navigation follows the remap');
      expect((link.rowIndex, link.colIndex), (3, 3));

      final usage = await b.select(b.usageEvents).get();
      expect(usage.map((u) => u.childId).toSet(), {restored.id});
      final tappedCellIds = usage.map((u) => u.cellId).toSet();
      final allCellIds = (await b.select(b.boardCells).get()).map((c) => c.id);
      expect(allCellIds, containsAll(tappedCellIds));

      expect(await b.getPredictions(restored.id, 'want'), ['apple']);
      // The existing Alex is untouched
      expect(await b.getPredictions(otherAlex, 'want'), isEmpty);
    });
  });

  group('read', () {
    test('previews what is inside', () async {
      await seed(a);
      final when = DateTime.utc(2026, 12, 29, 15);
      final backup = serviceFor(b, 'b')
          .read(await serviceFor(a, 'a').createBackup(now: when));
      expect(backup.createdAt, when);
      expect(backup.appVersion, appVersion);
      expect(backup.profiles.map((p) => p.name), ['Alex', 'Sam']);
      expect(backup.boards, hasLength(2));
      expect(backup.cells, hasLength(5));
      expect(backup.learnedWordPairs, 1);
      expect(backup.imageCount, 2);
    });

    final svc = BackupService(makeTestDb(), imagesDir: () async => tmp);
    Matcher message(Object m) =>
        throwsA(isA<BackupException>().having((e) => e.message, 'message', m));

    test('rejects a file that is not a zip', () {
      expect(() => svc.read(Uint8List.fromList(utf8.encode('hello'))),
          message(contains("isn't a Sprout backup")));
    });

    test('rejects a zip without sprout.json', () {
      expect(() => svc.read(zip({'other.txt': 'x'})),
          message(contains("isn't a Sprout backup")));
    });

    test('rejects another format', () {
      expect(
          () => svc.read(zip({'sprout.json': '{"format":"other","version":1}'})),
          message(contains("isn't a Sprout backup")));
    });

    test('asks for an update when the backup is newer', () {
      expect(
          () => svc.read(zip({
                'sprout.json':
                    '{"format":"sprout-backup","version":${backupVersion + 1}}'
              })),
          message(contains('newer version of Sprout')));
    });

    test('reads a version 1 backup, from before the prediction setting',
        () {
      final bytes = zip({
        'sprout.json': jsonEncode({
          'format': 'sprout-backup',
          'version': 1,
          'createdAt': '2026-12-29T00:00:00Z',
          'tables': {
            'childProfiles': [
              {
                'id': 1, 'name': 'Alex', 'avatarPath': null, 'gridColumns': 3,
                'gridRows': 3, 'voiceIdentifier': null, 'voiceRate': 0.5,
                'voicePitch': 1.0, 'voiceVolume': 1.0, 'accessMethod': 'touch',
                'scanSpeedMs': 1500, 'createdAt': 0, 'updatedAt': 0,
              }
            ],
          },
        }),
      });
      final profile = svc.read(bytes).profiles.single;
      expect(profile.name, 'Alex');
      expect(profile.showPredictions, isFalse);
    });

    test('calls a malformed backup damaged', () {
      expect(
          () => svc.read(zip({
                'sprout.json':
                    '{"format":"sprout-backup","version":1,"createdAt":"2026-12-29T00:00:00Z","tables":{"boards":[{"id":"x"}]}}'
              })),
          message(contains('damaged')));
    });

    test('ignores image entries outside images/', () async {
      final bytes = zip({
        'sprout.json': jsonEncode({
          'format': 'sprout-backup',
          'version': 1,
          'createdAt': '2026-12-29T00:00:00Z',
          'tables': {},
          'images': {'cell:1': '../../evil.png'},
        }),
        '../../evil.png': 'x',
      });
      expect(svc.read(bytes).imageCount, 0);
    });
  });

  test('a restore that fails part-way changes nothing', () async {
    await seed(a);
    await b.insertProfile(ChildProfilesCompanion.insert(name: 'Keep me'));

    // Break one row: labels are limited to 200 characters
    final archive = ZipDecoder()
        .decodeBytes(await serviceFor(a, 'a').createBackup());
    final data = jsonDecode(utf8.decode(
        archive.findFile('sprout.json')!.content as List<int>)) as Map;
    ((data['tables'] as Map)['boardCells'] as List).last['label'] = 'x' * 201;
    final broken = zip({'sprout.json': jsonEncode(data)});

    final svc = serviceFor(b, 'b');
    final backup = svc.read(broken);
    await expectLater(svc.restore(backup, RestoreMode.replace), throwsA(anything));
    expect((await b.getAllProfiles()).map((p) => p.name), ['Keep me']);
  });

  group('Open Board Format copy', () {
    test('writes a manifest and one board file each', () async {
      final ids = await seed(a);
      final archive =
          ZipDecoder().decodeBytes(await serviceFor(a, 'a').createBackup());
      Map json(String name) => jsonDecode(
          utf8.decode(archive.findFile(name)!.content as List<int>)) as Map;

      final manifest = json('manifest.json');
      expect(manifest['format'], 'open-board-0.1');
      expect(manifest['root'], 'boards/${ids.home}.obf');

      final home = json('boards/${ids.home}.obf');
      expect(home['format'], 'open-board-0.1');
      final grid = home['grid'] as Map;
      expect((grid['rows'], grid['columns']), (4, 4));
      final buttons = home['buttons'] as List;
      final want = buttons.firstWhere((x) => x['label'] == 'want') as Map;
      expect((grid['order'] as List)[1][2], want['id']);
      expect(want['background_color'], 'rgb(22, 163, 74)');
      expect(want['vocalization'], 'I want');
      final link = buttons.firstWhere((x) => x['label'] == 'food') as Map;
      expect(link['load_board'], {'path': 'boards/${ids.food}.obf'});
      expect(buttons.any((x) => x['label'] == 'Biscuit'), isFalse,
          reason: 'hidden cells stay out of the OBF copy');
    });
  });

  test('backupFileName', () {
    expect(backupFileName(DateTime(2026, 1, 5)), 'Sprout backup 2026-01-05.sprout');
  });

  test('appVersion matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version:\s*([0-9.]+)', multiLine: true)
        .firstMatch(pubspec)!
        .group(1);
    expect(appVersion, version);
  });
}
