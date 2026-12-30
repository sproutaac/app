import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants/app_theme.dart';
import '../../screens/backup/backup_flow.dart';
import '../onboarding_widgets.dart';
import '../onboarding_provider.dart';

class StepWelcome extends ConsumerWidget {
  final VoidCallback onNext;

  /// Opened from the home screen (#53): called after a restore
  final VoidCallback? onRestored;
  final bool emptyDevice;

  const StepWelcome({
    super.key,
    required this.onNext,
    this.onRestored,
    this.emptyDevice = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F5C2E), Color(0xFF1A8C45)],
        ),
      ),
      child: SafeArea(
        child: FillOrScroll(
          maxWidth: 520,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 2),

                // Logo mark
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Center(
                    child: Image.asset('assets/images/sprout-mark.png',
                        height: 60, semanticLabel: 'Sprout AAC logo'),
                  ),
                ),
                const SizedBox(height: 24),

                const Text(
                  'Sprout',
                  style: TextStyle(
                    fontFamily: AppFonts.heading,
                    fontSize: 42,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'AAC',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFA8F0C0),
                    letterSpacing: 3,
                  ),
                ),

                const SizedBox(height: 40),

                const Text(
                  "Let's build your child's\nfirst communication board.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  "Takes about 5 minutes.\nYou can change everything later.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.white.withValues(alpha: 0.7),
                    height: 1.5,
                  ),
                ),

                const Spacer(flex: 3),

                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onNext,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0F5C2E),
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text("Let's go"),
                  ),
                ),

                const SizedBox(height: 16),

                // A new or replaced device: bring everything back from a
                // backup instead of starting over (#18)
                TextButton(
                  onPressed: () async {
                    if (!await runRestore(context, ref,
                        emptyDevice: emptyDevice)) {
                      return;
                    }
                    if (onRestored != null) {
                      onRestored!();
                    } else {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('onboarding_complete', true);
                      ref.invalidate(onboardingCompleteProvider);
                    }
                  },
                  child: Text(
                    'Restore from a backup',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 14,
                    ),
                  ),
                ),

                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
