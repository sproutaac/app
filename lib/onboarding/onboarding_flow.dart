import 'package:flutter/material.dart';
import '../constants/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'onboarding_provider.dart';
import 'steps/step_welcome.dart';
import 'steps/step_profile.dart';
import 'steps/step_template.dart';
import 'steps/step_personalize.dart';
import 'steps/step_pin.dart';
import 'steps/step_done.dart';

// ─── Onboarding Flow Shell ────────────────────────────────────────────────────
//
// Wrap your existing MainApp widget with OnboardingGate:
//
//   class MyApp extends StatelessWidget {
//     @override
//     Widget build(BuildContext context) {
//       return MaterialApp(
//         home: OnboardingGate(child: ProfileSelectionScreen()),
//       );
//     }
//   }
//
// OnboardingGate checks shared_preferences on first load. If onboarding has
// never been completed, it shows the flow. After completion it shows `child`.

class OnboardingGate extends ConsumerWidget {
  final Widget child;
  const OnboardingGate({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncComplete = ref.watch(onboardingCompleteProvider);

    return asyncComplete.when(
      loading: () => const Scaffold(
        backgroundColor: Color(0xFF0F5C2E),
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      ),
      error: (_, __) => child, // fail open — don't block app
      data: (complete) => complete ? child : const OnboardingFlow(),
    );
  }
}

// ─── Onboarding Flow ──────────────────────────────────────────────────────────

class OnboardingFlow extends ConsumerStatefulWidget {
  /// Set when the home screen opens setup to add a profile (#53): called
  /// when it's done (or a backup was restored), instead of leaving first run.
  /// Null on first run.
  final VoidCallback? onFinished;

  /// Whether the device has no profiles yet: restore then replaces nothing,
  /// so it doesn't ask whether to add or replace.
  final bool emptyDevice;

  const OnboardingFlow({super.key, this.onFinished, this.emptyDevice = true});

  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  static const int _totalPages = 6;

  void _nextPage() {
    if (_currentPage < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _cancel() async {
    final leave = _currentPage == 0 ||
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Stop adding this profile?'),
                content: const Text("What you've entered so far won't be saved."),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Keep going'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Stop'),
                  ),
                ],
              ),
            ) ==
            true;
    if (leave && mounted) Navigator.of(context).pop();
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Stack(
        children: [
          PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(), // navigation is explicit
            onPageChanged: (page) => setState(() => _currentPage = page),
            children: [
              StepWelcome(
                onNext: _nextPage,
                onRestored: widget.onFinished,
                emptyDevice: widget.emptyDevice,
              ),
              StepProfile(onNext: _nextPage, onBack: _previousPage),
              StepTemplate(onNext: _nextPage, onBack: _previousPage),
              StepPersonalize(onNext: _nextPage, onBack: _previousPage),
              StepPin(onNext: _nextPage, onBack: _previousPage), // #52
              StepDone(onFinished: widget.onFinished),
            ],
          ),
          // Progress dots (hidden on welcome and done screens)
          if (_currentPage > 0 && _currentPage < _totalPages - 1)
            Positioned(
              top: MediaQuery.of(context).padding.top + 12,
              left: 0,
              right: 0,
              child: _ProgressDots(
                current: _currentPage - 1,
                total: _totalPages - 2, // exclude welcome + done
              ),
            ),
          // Opened from the home screen: a way out (#53)
          if (widget.onFinished != null && _currentPage < _totalPages - 1)
            Positioned(
              top: MediaQuery.of(context).padding.top + 4,
              right: 8,
              child: IconButton(
                key: const Key('cancel-setup'),
                tooltip: 'Cancel adding a profile',
                icon: Icon(Icons.close,
                    color: _currentPage == 0 ? Colors.white : Colors.black54),
                onPressed: _cancel,
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Progress Dots ────────────────────────────────────────────────────────────

class _ProgressDots extends StatelessWidget {
  final int current;
  final int total;

  const _ProgressDots({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: active ? 20 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: active ? const Color(0xFF1A8C45) : const Color(0xFFB8D9C4),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}
