// ============================================================
// profile_selection_screen.dart
// First screen shown at launch. Shows child profiles.
// Large, friendly, minimal UI — children may use this too.
// ============================================================

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../main.dart';
import '../../models/database.dart';
import '../../constants/app_theme.dart';
import '../../widgets/profile/profile_photo.dart';
import '../../services/pin_store.dart';
import '../../widgets/pin/pin_dialogs.dart';
import '../backup/backup_flow.dart';
import '../communication/communication_screen.dart';

class ProfileSelectionScreen extends ConsumerWidget {
  const ProfileSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(dbProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            // App header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 8),
              child: Column(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset('assets/images/sprout-mark.png',
                          height: 36, semanticLabel: 'Sprout AAC logo'),
                      const SizedBox(width: 10),
                      const Text(
                        'Sprout',
                        style: TextStyle(
                          fontFamily: AppFonts.heading,
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Who is communicating today?',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.black54,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 32),

            // Profile grid
            Expanded(
              child: StreamBuilder<List<ChildProfile>>(
                stream: db.watchAllProfiles(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final profiles = snapshot.data ?? [];

                  if (profiles.isEmpty) {
                    return _EmptyState(
                        onAdd: () =>
                            _addProfile(context, ref, db, emptyDevice: true));
                  }

                  // Centered, as wide as the cards need, on wide screens
                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                          maxWidth: (profiles.length + 1) * 256.0 + 48),
                      child: GridView.builder(
                        padding: const EdgeInsets.all(24),
                        // Two across on phones, more on tablets (#16)
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 240,
                          childAspectRatio: 0.85,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                        ),
                        itemCount: profiles.length + 1, // +1 for add button
                        itemBuilder: (context, index) {
                          if (index == profiles.length) {
                            return _AddProfileCard(
                              onTap: () => _addProfile(context, ref, db),
                            );
                          }
                          return _ProfileCard(
                            profile: profiles[index],
                            onTap: () =>
                                _selectProfile(context, ref, profiles[index]),
                            onDelete: () =>
                                _deleteProfile(context, ref, profiles[index]),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _selectProfile(
      BuildContext context, WidgetRef ref, ChildProfile profile) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CommunicationScreen(profile: profile),
      ),
    );
  }

  /// Delete a profile (#52): its PIN, then a confirmation suggesting a
  /// backup, then everything that's only its
  Future<void> _deleteProfile(
      BuildContext context, WidgetRef ref, ChildProfile profile) async {
    final name = profile.name;
    final pins = ref.read(pinStoreProvider);
    if (await pins.hasPin(profile.id)) {
      if (!context.mounted) return;
      final ok = await askForProfilePin(context, pins, profile.id,
          title: "Delete $name's profile",
          message: "Enter $name's PIN to delete this profile.",
          action: 'Continue');
      if (!ok) return;
    }
    if (!context.mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Delete $name's profile?"),
        content: Text(
            "This removes $name's board, buttons, photo and word history from "
            "this device. It can't be undone, so back up first if you might "
            'want it again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'backup'),
            child: const Text('Back up first'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(context, 'delete'),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (choice == 'backup') {
      await runBackup(context, ref);
      return;
    }
    if (choice != 'delete') return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    await ref.read(dbProvider).deleteProfile(profile.id);
    await pins.forget(profile.id);
    try {
      forgetPhoto(profile.avatarPath, await ref.read(photosDirProvider)());
    } catch (_) {
      // A leftover photo file is harmless; the profile is gone
    }
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text("Deleted $name's profile")));
  }

  Future<void> _addProfile(BuildContext context, WidgetRef ref, AppDatabase db,
      {bool emptyDevice = false}) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => _QuickAddProfileDialog(db: db),
    );
    // Bring profiles in from a backup instead (#50): preview, then add them
    // alongside or replace what's here
    if (choice == _restoreChoice && context.mounted) {
      await runRestore(context, ref, emptyDevice: emptyDevice);
    }
  }
}

class _ProfileCard extends StatelessWidget {
  final ChildProfile profile;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ProfileCard(
      {required this.profile, required this.onTap, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _card(context),
        // Caregiver options (#52): behind the profile's PIN
        Positioned(
          top: 2,
          right: 2,
          child: PopupMenuButton<String>(
            tooltip: 'Options for ${profile.name}',
            icon: const Icon(Icons.more_vert, color: Colors.black45),
            onSelected: (_) => onDelete(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.delete_outline, color: Colors.red.shade700),
                    const SizedBox(width: 12),
                    Flexible(child: Text("Delete ${profile.name}'s profile")),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: LayoutBuilder(builder: (context, box) {
          // Photo up to 44 pt, smaller on short cards (narrow phones) so a
          // two-line name still fits
          final radius = (box.maxHeight * 0.24).clamp(28.0, 44.0);
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Their photo (#43) or first letter: how a child who can't read
              // yet finds their own board. A little smaller on narrow phones.
              ProfilePhoto(
                  name: profile.name, path: profile.avatarPath, radius: radius),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  profile.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${profile.gridColumns}×${profile.gridRows} grid',
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.black45,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _AddProfileCard extends StatelessWidget {
  final VoidCallback onTap;

  const _AddProfileCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.3),
            width: 2,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_rounded,
                size: 48,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Add Child',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;

  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.record_voice_over_outlined,
                size: 80, color: AppColors.primaryLight),
            const SizedBox(height: 24),
            const Text(
              'Welcome to Sprout',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            const Text(
              'Create a profile to get started.\nSprout is completely free — always.',
              style: TextStyle(
                fontSize: 16,
                color: Colors.black54,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Create First Profile'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                textStyle: const TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Quick-add dialog for initial profile creation
/// What the add dialog returns when Restore from a backup is chosen
const _restoreChoice = 'restore';

class _QuickAddProfileDialog extends ConsumerStatefulWidget {
  final AppDatabase db;
  const _QuickAddProfileDialog({required this.db});

  @override
  ConsumerState<_QuickAddProfileDialog> createState() =>
      _QuickAddProfileDialogState();
}

class _QuickAddProfileDialogState
    extends ConsumerState<_QuickAddProfileDialog> {
  final _nameController = TextEditingController();
  int _gridSize = 9; // 3x3 default
  bool _saving = false;
  String? _photo; // picked, copied in once the profile exists (#43)
  // Every board has its own Edit Mode PIN, chosen here (#52)
  final _pin = TextEditingController();
  final _pinConfirm = TextEditingController();
  String? _pinError;

  @override
  void dispose() {
    _nameController.dispose();
    _pin.dispose();
    _pinConfirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create Child Profile'),
      content: SingleChildScrollView(
          child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                ProfilePhoto(
                  name:
                      _nameController.text.isEmpty ? '?' : _nameController.text,
                  path: _photo,
                  radius: 36,
                ),
                TextButton.icon(
                  onPressed: () async {
                    final name = _nameController.text.trim();
                    final picked = await pickNewProfilePhoto(context, ref,
                        name: name.isEmpty ? 'this child' : name,
                        current: _photo);
                    if (picked != null && mounted) {
                      setState(() => _photo = picked);
                    }
                  },
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: Text(_photo == null ? 'Add a photo' : 'Change photo'),
                ),
              ],
            ),
          ),
          TextField(
            controller: _nameController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Child\'s name',
              hintText: 'e.g. Alex',
            ),
            autofocus: true,
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 20),
          const Text('Starting grid size:',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 9, label: Text('3×3\n9 cells')),
              ButtonSegment(value: 16, label: Text('4×4\n16 cells')),
              ButtonSegment(value: 25, label: Text('5×5\n25 cells')),
            ],
            selected: {_gridSize},
            onSelectionChanged: (v) => setState(() => _gridSize = v.first),
          ),
          const SizedBox(height: 8),
          const Text(
            'You can change this later.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 20),
          const Text('Edit Mode PIN',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            "4 digits, so children can't accidentally edit this board.",
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          PinFields(
            pin: _pin,
            confirm: _pinConfirm,
            error: _pinError,
            onChanged: () => setState(() => _pinError = null),
            onSubmitted: _save,
          ),
        ],
      )),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.restore_outlined),
          label: const Text('Restore from a backup'),
          onPressed:
              _saving ? null : () => Navigator.pop(context, _restoreChoice),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Create'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final pinProblemText = pinProblem(_pin.text, _pinConfirm.text);
    if (pinProblemText != null) {
      setState(() => _pinError = pinProblemText);
      return;
    }

    setState(() => _saving = true);

    final cols = _gridSize == 9
        ? 3
        : _gridSize == 16
            ? 4
            : 5;

    final profileId =
        await widget.db.insertProfile(ChildProfilesCompanion.insert(
      name: name,
      gridColumns: Value(cols),
      gridRows: Value(cols),
    ));
    await ref.read(pinStoreProvider).setPin(profileId, _pin.text.trim());
    if (_photo != null) {
      try {
        final dir = await ref.read(photosDirProvider)();
        await widget.db
            .setAvatarPath(profileId, await keepPhoto(_photo!, dir, profileId));
      } catch (_) {
        // The profile matters more than the photo; it can be added later
      }
    }

    // Create an empty home board so CommunicationScreen has something to stream
    await widget.db.insertBoard(BoardsCompanion.insert(
      childId: profileId,
      name: 'Home Board',
      isHomeBoard: const Value(true),
      gridColumns: Value(cols),
      gridRows: Value(cols),
    ));

    if (mounted) Navigator.pop(context);
  }
}
