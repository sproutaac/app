import 'package:flutter/material.dart';
import '../constants/app_theme.dart';

// ─── Step Shell ───────────────────────────────────────────────────────────────
// Wraps every step with safe area, back button, and consistent padding.

/// Fills the screen when the content fits (so Spacers push buttons to the
/// bottom) and scrolls when it doesn't: small phones, large text (#16).
class FillOrScroll extends StatelessWidget {
  final Widget child;

  /// Keeps content a readable width on tablets, centered.
  final double maxWidth;

  const FillOrScroll({super.key, required this.child, this.maxWidth = 640});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: IntrinsicHeight(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class OnboardingStepShell extends StatelessWidget {
  final Widget child;
  final VoidCallback? onBack;

  /// False when [child] scrolls itself (a list that fills the space).
  final bool scrollable;

  const OnboardingStepShell({
    super.key,
    required this.child,
    this.onBack,
    this.scrollable = true,
  });

  @override
  Widget build(BuildContext context) {
    // Less top space on short screens
    final top = MediaQuery.sizeOf(context).height < 700 ? 24.0 : 56.0;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(24, top, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onBack != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: GestureDetector(
                onTap: onBack,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_ios_new,
                        size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text(
                      'Back',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(child: child),
        ],
      ),
    );
    return SafeArea(
      child: scrollable
          ? FillOrScroll(child: content)
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: content,
              ),
            ),
    );
  }
}

// ─── Heading ──────────────────────────────────────────────────────────────────

class OnboardingHeading extends StatelessWidget {
  final String title;
  final String? subtitle;

  const OnboardingHeading({
    super.key,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: AppColors.forest,
            fontFamily: AppFonts.heading,
            height: 1.2,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 15,
              color: Colors.grey.shade600,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Label ────────────────────────────────────────────────────────────────────

class OnboardingLabel extends StatelessWidget {
  final String text;
  const OnboardingLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: Color(0xFF1A1A1A),
      ),
    );
  }
}

// ─── Choice Chip ──────────────────────────────────────────────────────────────

class ChoiceChipOption extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  /// When set (e.g. 'in v0.4'), the option isn't built yet: it's shown
  /// greyed, can't be picked, and a tap says when it's coming (#55)
  final String? comingIn;

  const ChoiceChipOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.comingIn,
  });

  @override
  Widget build(BuildContext context) {
    final coming = comingIn;
    if (coming != null) {
      // Same size as the other options, so the row doesn't reflow; a tap
      // says when it's coming
      return Semantics(
        label: '$label, coming $coming',
        button: true,
        enabled: false,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () {
            final messenger = ScaffoldMessenger.maybeOf(context);
            messenger?.hideCurrentSnackBar();
            messenger?.showSnackBar(SnackBar(
              content: Text(
                  '$label is coming $coming. Sprout works by touch for now.'),
            ));
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F2EE),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.grey.shade300, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: Colors.grey.shade400),
                  const SizedBox(width: 6),
                ],
                Text(label,
                    style: TextStyle(
                        fontSize: 14, color: Colors.grey.shade500)),
              ],
            ),
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.selectedTint : Colors.white,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? const Color(0xFF1A8C45) : Colors.grey.shade300,
            width: selected ? 2 : 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 16,
                color:
                    selected ? const Color(0xFF1A8C45) : Colors.grey.shade600,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color:
                    selected ? const Color(0xFF0F5C2E) : Colors.grey.shade700,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Continue Button ──────────────────────────────────────────────────────────

class OnboardingContinueButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  const OnboardingContinueButton({
    super.key,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF1A8C45),
          disabledBackgroundColor: Colors.grey.shade200,
          disabledForegroundColor: Colors.grey.shade400,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}
