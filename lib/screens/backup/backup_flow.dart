// ============================================================
// backup_flow.dart — the caregiver side of backup and restore (#18)
//
// Reached from Edit Mode (behind the caregiver PIN) and, on a new device
// with no profiles yet, from the onboarding welcome screen.
// ============================================================

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants/app_theme.dart';
import '../../main.dart';
import '../../services/backup_service.dart';

/// SharedPreferences key: ISO time of the last backup made on this device
const lastBackupKey = 'last_backup_at';

// ── Platform file handling (swapped out in tests) ────────────

abstract class BackupFiles {
  /// Hands the backup to the family: the share sheet on phones and tablets
  /// (Files, AirDrop, Drive, email), a save dialog on the Mac. Returns false
  /// if they cancelled.
  Future<bool> export(Uint8List bytes, String fileName, Rect? origin);

  /// Lets the family pick a backup file. Null if they cancelled.
  Future<Uint8List?> pick();
}

class PlatformBackupFiles implements BackupFiles {
  const PlatformBackupFiles();

  bool get _desktop =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  @override
  Future<bool> export(Uint8List bytes, String fileName, Rect? origin) async {
    if (_desktop) {
      final path = await FilePicker.saveFile(
        dialogTitle: 'Save backup',
        fileName: fileName,
        bytes: bytes,
      );
      if (path == null) return false;
      // Desktop pickers only return the chosen path
      await File(path).writeAsBytes(bytes, flush: true);
      return true;
    }
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    final result = await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/zip')],
      subject: fileName,
      sharePositionOrigin: origin,
    ));
    return result.status != ShareResultStatus.dismissed;
  }

  @override
  Future<Uint8List?> pick() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Choose a Sprout backup',
      withData: true,
    );
    final file = result?.files.singleOrNull;
    if (file == null) return null;
    return file.bytes ??
        (file.path == null ? null : await File(file.path!).readAsBytes());
  }
}

final backupFilesProvider =
    Provider<BackupFiles>((ref) => const PlatformBackupFiles());

final backupServiceProvider = Provider<BackupService>((ref) => BackupService(
      ref.watch(dbProvider),
      imagesDir: () async => Directory(p.join(
          (await getApplicationDocumentsDirectory()).path, 'custom_images')),
    ));

/// When this device last made a backup (null: never). Invalidate after one.
final lastBackupProvider = FutureProvider<DateTime?>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(lastBackupKey);
  return raw == null ? null : DateTime.tryParse(raw);
});

// ── Back up ──────────────────────────────────────────────────

Future<void> runBackup(BuildContext context, WidgetRef ref,
    {Rect? origin}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final now = DateTime.now();
    final bytes = await ref.read(backupServiceProvider).createBackup(now: now);
    final done = await ref
        .read(backupFilesProvider)
        .export(bytes, backupFileName(now), origin);
    if (!done) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lastBackupKey, now.toUtc().toIso8601String());
    ref.invalidate(lastBackupProvider);
    messenger?.showSnackBar(const SnackBar(
      content: Text('Backup saved. Keep it somewhere other than this device.'),
    ));
  } catch (_) {
    messenger?.showSnackBar(const SnackBar(
      content: Text("Couldn't make the backup. Nothing was changed."),
    ));
  }
}

// ── Restore ──────────────────────────────────────────────────

/// Picks a backup, shows what's in it and restores it. On a device with no
/// profiles yet ([emptyDevice]) there's nothing to replace or keep, so it
/// skips that choice. Returns true once something was restored.
Future<bool> runRestore(BuildContext context, WidgetRef ref,
    {bool emptyDevice = false}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final service = ref.read(backupServiceProvider);

  final bytes = await ref.read(backupFilesProvider).pick();
  if (bytes == null || !context.mounted) return false;

  final BackupContents backup;
  try {
    backup = service.read(bytes);
  } on BackupException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }

  final mode = await showDialog<RestoreMode>(
    context: context,
    builder: (_) =>
        RestorePreviewDialog(backup: backup, emptyDevice: emptyDevice),
  );
  if (mode == null || !context.mounted) return false;

  if (mode == RestoreMode.replace && !emptyDevice) {
    final sure = await showDialog<bool>(
      context: context,
      builder: (_) => const _ConfirmReplaceDialog(),
    );
    if (sure != true || !context.mounted) return false;
  }

  try {
    await service.restore(backup, mode);
  } catch (_) {
    messenger?.showSnackBar(const SnackBar(
      content: Text("Couldn't restore this backup. Nothing was changed."),
    ));
    return false;
  }
  messenger?.showSnackBar(const SnackBar(content: Text('Backup restored.')));
  return true;
}

class RestorePreviewDialog extends StatelessWidget {
  final BackupContents backup;
  final bool emptyDevice;

  const RestorePreviewDialog(
      {super.key, required this.backup, required this.emptyDevice});

  @override
  Widget build(BuildContext context) {
    final names = backup.profiles.map((p) => p.name).join(', ');
    final made = MaterialLocalizations.of(context)
        .formatMediumDate(backup.createdAt.toLocal());
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

    return AlertDialog(
      title: const Text('Restore this backup?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Made $made', style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 12),
            _Line(Icons.person_outline,
                '${count(backup.profiles.length, 'profile', 'profiles')}${names.isEmpty ? '' : ': $names'}'),
            _Line(Icons.grid_view_outlined,
                '${count(backup.boards.length, 'board', 'boards')}, ${count(backup.cells.length, 'button', 'buttons')}'),
            if (backup.learnedWordPairs > 0)
              _Line(Icons.auto_awesome_outlined,
                  '${count(backup.learnedWordPairs, 'learned word pair', 'learned word pairs')} for predictions'),
            if (backup.imageCount > 0)
              _Line(Icons.photo_outlined,
                  count(backup.imageCount, 'photo', 'photos')),
            if (!emptyDevice) ...[
              const SizedBox(height: 12),
              const Text(
                'Replace deletes everything on this device first. '
                'Add keeps what is here and adds these profiles alongside.',
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (emptyDevice)
          FilledButton(
            onPressed: () => Navigator.pop(context, RestoreMode.replace),
            child: const Text('Restore'),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.pop(context, RestoreMode.add),
            child: const Text('Add'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, RestoreMode.replace),
            child: const Text('Replace'),
          ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Line(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      );
}

class _ConfirmReplaceDialog extends StatelessWidget {
  const _ConfirmReplaceDialog();

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Replace everything on this device?'),
        content: const Text(
          'Every profile, board and button on this device will be deleted '
          'and replaced with the backup. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB91C1C)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      );
}

/// Edit Mode reminder, shown until the first backup on this device.
class BackupReminder extends ConsumerWidget {
  const BackupReminder({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(lastBackupProvider);
    if (last.valueOrNull != null || last.isLoading) {
      return const SizedBox.shrink();
    }
    // A soft card rather than a full-width band (#54), except on short
    // screens, where the buttons need every point
    final card = MediaQuery.sizeOf(context).height >= 700;
    return Padding(
        padding:
            card ? const EdgeInsets.fromLTRB(12, 10, 12, 2) : EdgeInsets.zero,
        child: Material(
          color: AppColors.selectedTint,
          borderRadius: BorderRadius.circular(card ? 12 : 0),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.cloud_off_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Nothing is backed up yet. If this device is lost or '
                    'replaced, the boards go with it.',
                  ),
                ),
                Builder(
                  builder: (btnContext) => TextButton(
                    onPressed: () => runBackup(btnContext, ref,
                        origin: _originOf(btnContext)),
                    child: const Text('Back up'),
                  ),
                ),
              ],
            ),
          ),
        ));
  }
}

/// Where the share sheet should point from (iPad needs it).
Rect? _originOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

Rect? backupOriginOf(BuildContext context) => _originOf(context);
