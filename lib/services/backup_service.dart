// ============================================================
// backup_service.dart — local backup and restore (#18)
//
// A backup is one zip file (`.sprout`) holding:
//   sprout.json      every row of every table + settings. The only part
//                    restore reads. Versioned (`version`), so a newer app
//                    can read older backups.
//   images/…         family photos used on cells or as profile avatars.
//   manifest.json    + boards/<id>.obf: each board in Open Board Format, so
//                    the boards are readable by other AAC tools (OBZ layout).
//
// Not included, on purpose: the caregiver PIN (set a new one on the new
// device) and ARASAAC symbol images (cells keep the public symbol URL; the
// pictures download again the first time the board is shown online).
//
// Restore either replaces everything on the device, keeping the backup's
// own ids so navigation links and cell positions come back exactly, or adds
// the backup's profiles next to the existing ones, with every id remapped.
// Both run in one transaction: a bad file changes nothing.
// ============================================================

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:path/path.dart' as p;

import '../constants/app_info.dart';
import '../models/database.dart';

const backupFormat = 'sprout-backup';

/// Bump when the shape of sprout.json changes, and teach [_upgrade] to read
/// the old shape.
///   1 — first version (#18)
///   2 — profiles gain `showPredictions` (#19)
///   3 — profiles gain `pendingFavorites` (#46); nullable, so older files
///       need no change
const backupVersion = 3;

const backupExtension = 'sprout';

// Limits for files from elsewhere (a backup can arrive by email or AirDrop)
const _maxEntries = 5000;
const _maxTotalBytes = 300 * 1024 * 1024;
const _maxImageBytes = 15 * 1024 * 1024;
const _imageExtensions = {'.png', '.jpg', '.jpeg', '.gif', '.webp', '.heic'};

/// Thrown for any file that isn't a backup this app can read. [message] is
/// written for the caregiver.
class BackupException implements Exception {
  final String message;
  const BackupException(this.message);
  @override
  String toString() => message;
}

enum RestoreMode {
  /// Delete everything on this device, then restore the backup exactly.
  replace,

  /// Keep what's here and add the backup's profiles alongside.
  add,
}

/// What a backup holds, for the preview before restoring.
class BackupContents {
  final DateTime createdAt;
  final String appVersion;
  final List<ChildProfile> profiles;
  final List<Board> boards;
  final List<BoardCell> cells;
  final List<UsageEvent> usageEvents;
  final List<PredictionWeight> predictionWeights;
  final Map<String, Object?> settings;

  /// Archive path of each image, keyed by `cell:<id>` or `avatar:<id>`.
  final Map<String, String> imagePaths;
  final Map<String, Uint8List> _images;

  BackupContents._({
    required this.createdAt,
    required this.appVersion,
    required this.profiles,
    required this.boards,
    required this.cells,
    required this.usageEvents,
    required this.predictionWeights,
    required this.settings,
    required this.imagePaths,
    required Map<String, Uint8List> images,
  }) : _images = images;

  int get imageCount => imagePaths.length;

  /// Distinct word pairs the prediction model has learned.
  int get learnedWordPairs => predictionWeights.length;
}

class BackupService {
  final AppDatabase db;

  /// Where restored photos are written (the app's documents folder in the
  /// app; a temp folder in tests).
  final Future<Directory> Function() imagesDir;

  BackupService(this.db, {required this.imagesDir});

  // ── Back up ────────────────────────────────────────────────

  Future<Uint8List> createBackup({
    Map<String, Object?> settings = const {},
    DateTime? now,
  }) async {
    final profiles = await db.select(db.childProfiles).get();
    final boards = await db.select(db.boards).get();
    final cells = await db.select(db.boardCells).get();
    final usage = await db.select(db.usageEvents).get();
    final weights = await db.select(db.predictionWeights).get();

    final archive = Archive();
    final imagePaths = <String, String>{};
    void addImage(String key, String? path) {
      if (path == null) return;
      final file = File(path);
      if (!file.existsSync()) return;
      final ext = p.extension(path).toLowerCase();
      if (!_imageExtensions.contains(ext)) return;
      final name = 'images/${key.replaceAll(':', '-')}$ext';
      final bytes = file.readAsBytesSync();
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
      imagePaths[key] = name;
    }

    for (final profile in profiles) {
      addImage('avatar:${profile.id}', profile.avatarPath);
    }
    for (final cell in cells) {
      addImage('cell:${cell.id}', cell.customImagePath);
    }

    final data = {
      'format': backupFormat,
      'version': backupVersion,
      'appVersion': appVersion,
      'createdAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'tables': {
        'childProfiles': [for (final r in profiles) r.toJson()],
        'boards': [for (final r in boards) r.toJson()],
        'boardCells': [for (final r in cells) r.toJson()],
        'usageEvents': [for (final r in usage) r.toJson()],
        'predictionWeights': [for (final r in weights) r.toJson()],
      },
      'settings': settings,
      'images': imagePaths,
    };
    _addJson(archive, 'sprout.json', data);

    // Open Board Format copy of each board, for other AAC tools
    final home = boards.where((b) => b.isHomeBoard).firstOrNull ??
        boards.firstOrNull;
    _addJson(archive, 'manifest.json', {
      'format': 'open-board-0.1',
      'root': home == null ? null : 'boards/${home.id}.obf',
      'paths': {
        'boards': {for (final b in boards) '${b.id}': 'boards/${b.id}.obf'},
        'images': {for (final e in imagePaths.entries) e.key: e.value},
      },
    });
    for (final board in boards) {
      _addJson(archive, 'boards/${board.id}.obf',
          boardToObf(board, cells.where((c) => c.boardId == board.id).toList(),
              imagePaths));
    }

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  // ── Read ───────────────────────────────────────────────────

  /// Parses and checks a backup without touching the database.
  BackupContents read(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: true);
    } catch (_) {
      throw const BackupException("This file isn't a Sprout backup.");
    }
    if (archive.length > _maxEntries ||
        archive.fold<int>(0, (n, f) => n + f.size) > _maxTotalBytes) {
      throw const BackupException('This backup is too large to restore.');
    }

    final dataFile = archive.findFile('sprout.json');
    if (dataFile == null) {
      throw const BackupException("This file isn't a Sprout backup.");
    }

    try {
      var data = jsonDecode(utf8.decode(dataFile.content as List<int>))
          as Map<String, dynamic>;
      if (data['format'] != backupFormat) {
        throw const BackupException("This file isn't a Sprout backup.");
      }
      final version = data['version'];
      if (version is! int || version < 1) {
        throw const BackupException("This file isn't a Sprout backup.");
      }
      if (version > backupVersion) {
        throw const BackupException(
            'This backup was made by a newer version of Sprout. '
            'Update the app, then try again.');
      }
      data = _upgrade(data, version);

      final tables = data['tables'] as Map<String, dynamic>;
      List<T> rows<T>(String key, T Function(Map<String, dynamic>) parse) =>
          [for (final r in (tables[key] as List? ?? const [])) parse(r as Map<String, dynamic>)];

      final imagePaths = <String, String>{};
      final images = <String, Uint8List>{};
      for (final e in (data['images'] as Map? ?? const {}).entries) {
        final path = e.value as String;
        final file = archive.findFile(path);
        if (!path.startsWith('images/') ||
            file == null ||
            file.size > _maxImageBytes ||
            !_imageExtensions.contains(p.extension(path).toLowerCase())) {
          continue; // a missing photo shouldn't block the rest
        }
        imagePaths[e.key as String] = path;
        images[path] = Uint8List.fromList(file.content as List<int>);
      }

      return BackupContents._(
        createdAt: DateTime.parse(data['createdAt'] as String),
        appVersion: data['appVersion'] as String? ?? '',
        profiles: rows('childProfiles', ChildProfile.fromJson),
        boards: rows('boards', Board.fromJson),
        cells: rows('boardCells', BoardCell.fromJson),
        usageEvents: rows('usageEvents', UsageEvent.fromJson),
        predictionWeights: rows('predictionWeights', PredictionWeight.fromJson),
        settings: Map<String, Object?>.from(data['settings'] as Map? ?? const {}),
        imagePaths: imagePaths,
        images: images,
      );
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(
          "This backup is damaged and can't be restored.");
    }
  }

  /// Converts an older sprout.json to the current shape, one version at a
  /// time, filling new columns with their defaults.
  Map<String, dynamic> _upgrade(Map<String, dynamic> data, int version) {
    final tables = data['tables'] as Map<String, dynamic>? ?? {};
    if (version < 2) {
      for (final row in (tables['childProfiles'] as List? ?? const [])) {
        (row as Map<String, dynamic>).putIfAbsent('showPredictions', () => false);
      }
    }
    return data;
  }

  // ── Restore ────────────────────────────────────────────────

  Future<void> restore(BackupContents backup, RestoreMode mode) async {
    final dir = await imagesDir();
    final written = <File>[];
    Future<String?> saveImage(String key) async {
      final path = backup.imagePaths[key];
      if (path == null) return null;
      if (!dir.existsSync()) dir.createSync(recursive: true);
      // Our own file name: nothing from the archive reaches the path
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final file = File(p.join(dir.path,
          'restored-$stamp-${written.length}${p.extension(path).toLowerCase()}'));
      await file.writeAsBytes(backup._images[path]!, flush: true);
      written.add(file);
      return file.path;
    }

    try {
      await db.transaction(() async {
        if (mode == RestoreMode.replace) {
          await _replace(backup, saveImage);
        } else {
          await _add(backup, saveImage);
        }
      });
    } catch (_) {
      for (final f in written) {
        if (f.existsSync()) f.deleteSync();
      }
      rethrow;
    }
  }

  Future<void> _replace(
      BackupContents b, Future<String?> Function(String) saveImage) async {
    await db.delete(db.usageEvents).go();
    await db.delete(db.predictionWeights).go();
    await db.delete(db.boardCells).go();
    await db.delete(db.boards).go();
    await db.delete(db.childProfiles).go();

    // Original ids, so navigation targets and the tap history line up
    for (final r in b.profiles) {
      await db.into(db.childProfiles).insert(
          r.copyWith(avatarPath: Value(await saveImage('avatar:${r.id}'))));
    }
    for (final r in b.boards) {
      await db.into(db.boards).insert(r);
    }
    for (final r in b.cells) {
      await db.into(db.boardCells).insert(r.copyWith(
          customImagePath: Value(await saveImage('cell:${r.id}'))));
    }
    for (final r in b.usageEvents) {
      await db.into(db.usageEvents).insert(r);
    }
    for (final r in b.predictionWeights) {
      await db.into(db.predictionWeights).insert(r);
    }
  }

  Future<void> _add(
      BackupContents b, Future<String?> Function(String) saveImage) async {
    final existingNames =
        (await db.select(db.childProfiles).get()).map((p) => p.name).toSet();
    final profileIds = <int, int>{};
    final boardIds = <int, int>{};
    final cellIds = <int, int>{};

    for (final r in b.profiles) {
      var name = r.name;
      if (existingNames.contains(name)) {
        name = '${r.name} (restored)'.characters.take(100).toString();
      }
      profileIds[r.id] = await db.into(db.childProfiles).insert(r
          .copyWith(
              name: name,
              avatarPath: Value(await saveImage('avatar:${r.id}')))
          .toCompanion(true)
          .copyWith(id: const Value.absent()));
    }
    for (final r in b.boards) {
      final childId = profileIds[r.childId];
      if (childId == null) continue; // orphan row
      boardIds[r.id] = await db.into(db.boards).insert(r
          .copyWith(childId: childId)
          .toCompanion(true)
          .copyWith(id: const Value.absent()));
    }
    for (final r in b.cells) {
      final boardId = boardIds[r.boardId];
      if (boardId == null) continue;
      cellIds[r.id] = await db.into(db.boardCells).insert(r
          .copyWith(
            boardId: boardId,
            targetBoardId: Value(
                r.targetBoardId == null ? null : boardIds[r.targetBoardId]),
            customImagePath: Value(await saveImage('cell:${r.id}')),
          )
          .toCompanion(true)
          .copyWith(id: const Value.absent()));
    }
    for (final r in b.usageEvents) {
      final childId = profileIds[r.childId];
      final cellId = cellIds[r.cellId];
      if (childId == null || cellId == null) continue;
      await db.into(db.usageEvents).insert(r
          .copyWith(childId: childId, cellId: cellId)
          .toCompanion(true)
          .copyWith(id: const Value.absent()));
    }
    for (final r in b.predictionWeights) {
      final childId = profileIds[r.childId];
      if (childId == null) continue;
      await db.into(db.predictionWeights).insert(r
          .copyWith(childId: childId)
          .toCompanion(true)
          .copyWith(id: const Value.absent()));
    }
  }
}

// ── Open Board Format ─────────────────────────────────────────

/// One board as OBF 0.1, in the same shape as the starter templates.
Map<String, Object?> boardToObf(
    Board board, List<BoardCell> cells, Map<String, String> imagePaths) {
  final visible = cells.where((c) => c.isVisible).toList();
  final order = List.generate(
      board.gridRows, (_) => List<String?>.filled(board.gridColumns, null));
  final images = <Map<String, Object?>>[];
  final buttons = <Map<String, Object?>>[];

  for (final c in visible) {
    final id = 'btn-${c.id}';
    if (c.rowIndex < board.gridRows && c.colIndex < board.gridColumns) {
      order[c.rowIndex][c.colIndex] = id;
    }
    String? imageId;
    final photo = imagePaths['cell:${c.id}'];
    if (photo != null) {
      imageId = 'img-${c.id}';
      images.add({'id': imageId, 'path': photo});
    } else if (c.symbolUrl != null && c.symbolUrl!.isNotEmpty) {
      imageId = 'img-${c.id}';
      images.add({'id': imageId, 'url': c.symbolUrl});
    }
    buttons.add({
      'id': id,
      'label': c.label,
      if (c.speakText != null) 'vocalization': c.speakText,
      if (imageId != null) 'image_id': imageId,
      'background_color': _rgb(c.backgroundColor),
      'row': c.rowIndex,
      'column': c.colIndex,
      if (c.actionType == 'navigate' && c.targetBoardId != null)
        'load_board': {'path': 'boards/${c.targetBoardId}.obf'},
      if (c.actionType == 'clear') 'action': ':clear',
      if (c.actionType == 'backspace') 'action': ':backspace',
      if (c.actionType == 'back') 'action': ':home',
    });
  }

  return {
    'format': 'open-board-0.1',
    'id': 'sprout-board-${board.id}',
    'locale': 'en-US',
    'name': board.name,
    'images': images,
    'sounds': const [],
    'buttons': buttons,
    'grid': {
      'rows': board.gridRows,
      'columns': board.gridColumns,
      'order': order,
    },
  };
}

/// '#4A90D9' → 'rgb(74, 144, 217)'; anything else passes through.
String _rgb(String hex) {
  final h = hex.replaceFirst('#', '');
  if (h.length != 6 || int.tryParse(h, radix: 16) == null) return hex;
  final v = int.parse(h, radix: 16);
  return 'rgb(${v >> 16 & 0xff}, ${v >> 8 & 0xff}, ${v & 0xff})';
}

void _addJson(Archive archive, String name, Object? json) {
  final bytes = utf8.encode(const JsonEncoder.withIndent(' ').convert(json));
  archive.addFile(ArchiveFile(name, bytes.length, bytes));
}

/// `Sprout backup 2026-12-29.sprout`
String backupFileName(DateTime when) {
  final d = when.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return 'Sprout backup ${d.year}-${two(d.month)}-${two(d.day)}.$backupExtension';
}
