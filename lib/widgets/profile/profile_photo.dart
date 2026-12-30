// ============================================================
// profile_photo.dart — profile photos (#43)
//
// Several children often share one device, and many can't read yet: their
// own face is how they find their board. A photo is taken or chosen by a
// caregiver (Edit Mode, or when creating a profile), copied into the app's
// own folder at a small size, and never leaves the device except in a
// backup the family makes.
// ============================================================

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../constants/app_theme.dart';
import '../../services/contrast.dart';
import '../../main.dart';
import '../../models/database.dart';

// ── Picking (swapped out in tests) ───────────────────────────

abstract class PhotoPicker {
  bool get hasCamera;

  /// Path of the chosen or taken photo, or null if cancelled.
  Future<String?> pick({required bool camera});
}

class PlatformPhotoPicker implements PhotoPicker {
  PlatformPhotoPicker();
  final _picker = ImagePicker();

  @override
  bool get hasCamera =>
      !kIsWeb && _picker.supportsImageSource(ImageSource.camera);

  @override
  Future<String?> pick({required bool camera}) async {
    final file = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      // A profile circle never needs more; keeps backups small
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
      preferredCameraDevice: CameraDevice.front,
    );
    return file?.path;
  }
}

final photoPickerProvider =
    Provider<PhotoPicker>((ref) => PlatformPhotoPicker());

/// Where profile photos live (the backup's photos go here too)
final photosDirProvider = Provider<Future<Directory> Function()>((ref) =>
    () async => Directory(p.join(
        (await getApplicationDocumentsDirectory()).path, 'custom_images')));

const _photoExtensions = {'.png', '.jpg', '.jpeg', '.gif', '.webp', '.heic'};

/// Copies a picked photo into the app's folder and returns the new path.
Future<String> keepPhoto(String picked, Directory dir, int profileId) async {
  if (!dir.existsSync()) dir.createSync(recursive: true);
  var ext = p.extension(picked).toLowerCase();
  if (!_photoExtensions.contains(ext)) ext = '.jpg';
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final dest = p.join(dir.path, 'avatar-$profileId-$stamp$ext');
  await File(picked).copy(dest);
  return dest;
}

/// Deletes a photo the app made (never a file elsewhere on the device).
void forgetPhoto(String? path, Directory dir) {
  if (path == null || !p.isWithin(dir.path, path)) return;
  final f = File(path);
  if (f.existsSync()) f.deleteSync();
}

enum _PhotoChoice { camera, library, remove }

/// Asks how to get a photo, showing the current one first so a caregiver
/// can see what they're replacing. Null if cancelled.
Future<_PhotoChoice?> _askSource(BuildContext context, PhotoPicker picker,
    {required String name,
    required String? current,
    Color color = AppColors.primaryLight}) {
  final hasPhoto = current != null;
  return showDialog<_PhotoChoice>(
    context: context,
    builder: (dialogContext) {
      Widget option(IconData icon, String label, _PhotoChoice choice) =>
          ListTile(
            leading: Icon(icon),
            title: Text(label),
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            onTap: () => Navigator.pop(dialogContext, choice),
          );
      return Dialog(
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          // Scrolls on short screens (a phone in landscape)
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                  child: Column(
                    children: [
                      ProfilePhoto(
                          key: const Key('current-photo'),
                          name: name,
                          path: current,
                          radius: 56,
                          color: color),
                      const SizedBox(height: 12),
                      Text(
                        hasPhoto ? "$name's photo" : 'No photo for $name yet',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                const SizedBox(height: 8),
                if (picker.hasCamera)
                  option(Icons.photo_camera_outlined, 'Take a photo',
                      _PhotoChoice.camera),
                option(Icons.photo_library_outlined, 'Choose a photo',
                    _PhotoChoice.library),
                if (hasPhoto)
                  option(Icons.delete_outline, 'Remove photo',
                      _PhotoChoice.remove),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Sets, replaces or removes a profile's photo. Returns true if it changed.
Future<bool> changeProfilePhoto(
    BuildContext context, WidgetRef ref, ChildProfile profile) async {
  final picker = ref.read(photoPickerProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final color = profileColorFor(profile.id);
  final choice = await _askSource(context, picker,
      name: profile.name, current: profile.avatarPath, color: color);
  if (choice == null) return false;

  final db = ref.read(dbProvider);
  final dir = await ref.read(photosDirProvider)();
  try {
    if (choice == _PhotoChoice.remove) {
      await db.setAvatarPath(profile.id, null);
      forgetPhoto(profile.avatarPath, dir);
      _confirm(messenger, profile.name, null,
          'Photo removed for ${profile.name}', color);
      return true;
    }
    final picked = await picker.pick(camera: choice == _PhotoChoice.camera);
    if (picked == null) return false;
    final kept = await keepPhoto(picked, dir, profile.id);
    await db.setAvatarPath(profile.id, kept);
    forgetPhoto(profile.avatarPath, dir);
    _confirm(
        messenger, profile.name, kept, 'Photo saved for ${profile.name}', color);
    return true;
  } catch (_) {
    messenger?.showSnackBar(const SnackBar(
        content: Text("Couldn't use that photo. Try another one.")));
    return false;
  }
}

/// Says it worked, with the photo now in use
void _confirm(ScaffoldMessengerState? messenger, String name, String? path,
    String message, Color color) {
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          ProfilePhoto(name: name, path: path, radius: 18, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    ));
}

/// Picks a photo before the profile exists (the create dialog). Returns the
/// picked file's path; save it with [keepPhoto] once the profile has an id.
Future<String?> pickNewProfilePhoto(BuildContext context, WidgetRef ref,
    {required String name, String? current}) async {
  final picker = ref.read(photoPickerProvider);
  final choice =
      await _askSource(context, picker, name: name, current: current);
  if (choice == null || choice == _PhotoChoice.remove) return null;
  try {
    return await picker.pick(camera: choice == _PhotoChoice.camera);
  } catch (_) {
    return null;
  }
}

// ── Showing ──────────────────────────────────────────────────

/// Each profile's own color, behind its letter and on its home screen card,
/// so a child who can't read yet can find theirs. Bright enough for dark
/// letters on all of them.
const profileColors = [
  Color(0xFF3DC46A), // leaf
  Color(0xFF64B5F6), // sky
  Color(0xFFFFB74D), // orange
  Color(0xFFB39DDB), // lavender
  Color(0xFFF48FB1), // pink
  Color(0xFFFFD54F), // yellow
  Color(0xFF4DD0C4), // teal
];

Color profileColorFor(int profileId) =>
    profileColors[(profileId - 1) % profileColors.length];

/// A round profile photo, or the name's first letter when there's no photo
/// or it can't be read.
class ProfilePhoto extends StatelessWidget {
  final String name;
  final String? path;
  final double radius;

  /// Behind the first letter when there's no photo
  final Color color;

  const ProfilePhoto({
    super.key,
    required this.name,
    required this.path,
    this.radius = 44,
    this.color = AppColors.primaryLight,
  });

  @override
  Widget build(BuildContext context) {
    final initial = Container(
      color: color,
      alignment: Alignment.center,
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w700,
          color: readableOn(color),
        ),
      ),
    );
    return SizedBox.square(
      dimension: radius * 2,
      child: ClipOval(
        child: path == null
            ? initial
            : Image.file(
                File(path!),
                key: ValueKey(path),
                fit: BoxFit.cover,
                semanticLabel: 'Photo of $name',
                errorBuilder: (_, __, ___) => initial,
              ),
      ),
    );
  }
}
