// step_pin.dart — the caregiver chooses this board's Edit Mode PIN (#52)

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/pin/pin_dialogs.dart';
import '../onboarding_provider.dart';
import '../onboarding_widgets.dart';

class StepPin extends ConsumerStatefulWidget {
  final VoidCallback onNext;
  final VoidCallback onBack;

  const StepPin({super.key, required this.onNext, required this.onBack});

  @override
  ConsumerState<StepPin> createState() => _StepPinState();
}

class _StepPinState extends ConsumerState<StepPin> {
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _ready => pinProblem(_pin.text, _confirm.text) == null;

  void _next() {
    final problem = pinProblem(_pin.text, _confirm.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    ref.read(onboardingProvider.notifier).setPin(_pin.text.trim());
    FocusScope.of(context).unfocus();
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingProvider);
    final name = state.childName.isNotEmpty ? state.childName : 'your child';

    return OnboardingStepShell(
      onBack: widget.onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OnboardingHeading(
            title: 'Choose a\ncaregiver PIN',
            subtitle:
                "Edit Mode for $name's board opens with this 4-digit PIN, so "
                "children can't change their board by accident. You can "
                'change it later in Edit Mode.',
          ),
          const SizedBox(height: 20),
          PinFields(
            pin: _pin,
            confirm: _confirm,
            error: _error,
            onChanged: () => setState(() => _error = null),
            onSubmitted: _next,
          ),
          const Spacer(),
          OnboardingContinueButton(
            label: 'Continue',
            enabled: _ready,
            onPressed: _next,
          ),
        ],
      ),
    );
  }
}
