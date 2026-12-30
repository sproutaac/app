// ============================================================
// profile_selection_screen.dart
// First screen shown at launch. Shows child profiles.
// Large, friendly, minimal UI — children may use this too.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../main.dart';
import '../../models/database.dart';
import '../../constants/app_theme.dart';
import '../../widgets/profile/profile_photo.dart';
import '../../services/pin_store.dart';
import '../../widgets/pin/pin_dialogs.dart';
import '../../onboarding/onboarding_flow.dart';
import '../../onboarding/onboarding_provider.dart';
import '../backup/backup_flow.dart';
import '../communication/communication_screen.dart';

class ProfileSelectionScreen extends ConsumerWidget {
  const ProfileSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(dbProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(
        children: [
          const _Header(),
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
                          _addProfile(context, ref, emptyDevice: true));
                }

                // Centered, as wide as the cards need, on wide screens
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: (profiles.length + 1) * 256.0 + 48),
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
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
                          return _FadeIn(
                            index: index,
                            child: _AddProfileCard(
                              onTap: () => _addProfile(context, ref),
                            ),
                          );
                        }
                        return _FadeIn(
                          index: index,
                          child: _ProfileCard(
                            profile: profiles[index],
                            onTap: () =>
                                _selectProfile(context, ref, profiles[index]),
                            onDelete: () =>
                                _deleteProfile(context, ref, profiles[index]),
                          ),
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

  /// Adding a profile goes through the same setup as first run (#53):
  /// starter board, favorites, photo, PIN, or restore from a backup
  Future<void> _addProfile(BuildContext context, WidgetRef ref,
      {bool emptyDevice = false}) async {
    ref.invalidate(onboardingProvider); // start from blank answers
    await Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (route) => OnboardingFlow(
        emptyDevice: emptyDevice,
        onFinished: () => Navigator.of(route).pop(),
      ),
    ));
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
    final color = profileColorFor(profile.id);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      elevation: 0,
      shadowColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.surfaceVariant),
          ),
          child: LayoutBuilder(builder: (context, box) {
            // Photo up to 44 pt, smaller on short cards (narrow phones) so a
            // two-line name still fits
            final radius = (box.maxHeight * 0.21).clamp(26.0, 44.0);
            const ring = 3.0;
            final content = 2 * (radius + ring) + 10 + 36 + 4 + 18;
            final top = ((box.maxHeight - content) / 2).clamp(8.0, 400.0);
            return Stack(
              children: [
                // The child's color across the top, to the photo's middle
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: top + ring + radius,
                  child: ColoredBox(color: color.withValues(alpha: 0.28)),
                ),
                Positioned.fill(
                  top: top,
                  child: Column(
                    children: [
                      // Their photo (#43) or first letter: how a child who
                      // can't read yet finds their own board
                      Container(
                        padding: const EdgeInsets.all(ring),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: ProfilePhoto(
                            name: profile.name,
                            path: profile.avatarPath,
                            radius: radius,
                            color: color),
                      ),
                      const SizedBox(height: 10),
                      Flexible(
                          child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          profile.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.onSurface,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )),
                      const SizedBox(height: 4),
                      Text(
                        '${profile.gridColumns}×${profile.gridRows} grid',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ),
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
            Image.asset('assets/images/sprout-mark.png',
                height: 80, excludeFromSemantics: true),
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

/// The green band at the top: the Sprout mark and the question, like
/// setup's Welcome screen
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.forest, AppColors.green],
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Two soft leaf-colored circles, just for warmth
            const Positioned(
              right: -40,
              top: -30,
              child: _Glow(size: 160, alpha: 0.14),
            ),
            const Positioned(
              left: -50,
              bottom: -70,
              child: _Glow(size: 180, alpha: 0.10),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, topInset + 28, 24, 28),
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
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Who is communicating today?',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      color: AppColors.fresh,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final double alpha;
  const _Glow({required this.size, required this.alpha});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.leaf.withValues(alpha: alpha),
        ),
      );
}

/// Cards rise in gently, one after another, when the screen opens; at once
/// when the device asks for less motion
class _FadeIn extends StatelessWidget {
  final int index;
  final Widget child;
  const _FadeIn({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + 50 * index.clamp(0, 6)),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child:
            Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}
