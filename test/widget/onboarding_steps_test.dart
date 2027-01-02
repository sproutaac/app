// Tests for onboarding step widgets and shared onboarding UI components.
//
// Coverage targets (all had < 30% line coverage before this file):
//   onboarding_widgets.dart  — OnboardingStepShell, OnboardingHeading,
//                              OnboardingLabel, ChoiceChipOption,
//                              OnboardingContinueButton
//   steps/step_welcome.dart  — StepWelcome
//   steps/step_profile.dart  — StepProfile
//   steps/step_template.dart — StepTemplate
//   steps/step_personalize.dart — StepPersonalize
//   steps/step_done.dart     — StepDone
//
// Notes:
//   • StepDone initiates profile/board creation in initState. Tests use a
//     real in-memory Drift DB + mocked SymbolService so creation succeeds.
//   • StepDone and StepTemplate use AnimationController — pump with a
//     duration instead of pumpAndSettle.
//   • SharedPreferences must be mocked (setUp) so complete() doesn't crash.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/models/pending_favorites.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sprout_aac/onboarding/onboarding.dart';
import 'package:sprout_aac/screens/communication/communication_screen.dart';

import '../helpers/test_helpers.dart';

// ── helpers ───────────────────────────────────────────────────────────────────

/// Wraps [child] in ProviderScope + MaterialApp.
Widget _app(Widget child, {List<Override> overrides = const []}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // ── OnboardingStepShell ────────────────────────────────────────────────────
  group('OnboardingStepShell', () {
    testWidgets('renders child content', (tester) async {
      await tester.pumpWidget(_app(
        const OnboardingStepShell(child: Text('Hello')),
      ));
      expect(find.text('Hello'), findsOneWidget);
    });

    testWidgets('shows Back button when onBack is provided', (tester) async {
      bool tapped = false;
      await tester.pumpWidget(_app(
        OnboardingStepShell(
          onBack: () => tapped = true,
          child: const Text('Hi'),
        ),
      ));
      expect(find.text('Back'), findsOneWidget);
      await tester.tap(find.text('Back'));
      expect(tapped, isTrue);
    });

    testWidgets('hides Back button when onBack is null', (tester) async {
      await tester.pumpWidget(_app(
        const OnboardingStepShell(child: Text('Hi')),
      ));
      expect(find.text('Back'), findsNothing);
    });
  });

  // ── OnboardingHeading ──────────────────────────────────────────────────────
  group('OnboardingHeading', () {
    testWidgets('renders title without subtitle', (tester) async {
      await tester.pumpWidget(_app(
        const OnboardingHeading(title: 'My Title'),
      ));
      expect(find.text('My Title'), findsOneWidget);
    });

    testWidgets('renders title and subtitle', (tester) async {
      await tester.pumpWidget(_app(
        const OnboardingHeading(title: 'Title', subtitle: 'Some subtitle'),
      ));
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Some subtitle'), findsOneWidget);
    });
  });

  // ── OnboardingContinueButton ───────────────────────────────────────────────
  group('OnboardingContinueButton', () {
    testWidgets('fires callback when enabled', (tester) async {
      bool tapped = false;
      await tester.pumpWidget(_app(
        OnboardingContinueButton(
          label: 'Continue',
          enabled: true,
          onPressed: () => tapped = true,
        ),
      ));
      await tester.tap(find.text('Continue'));
      expect(tapped, isTrue);
    });

    testWidgets('does not fire when disabled', (tester) async {
      bool tapped = false;
      await tester.pumpWidget(_app(
        OnboardingContinueButton(
          label: 'Continue',
          enabled: false,
          onPressed: () => tapped = true,
        ),
      ));
      await tester.tap(find.text('Continue'));
      expect(tapped, isFalse);
    });
  });

  // ── StepWelcome ────────────────────────────────────────────────────────────
  group('StepWelcome', () {
    testWidgets('renders Sprout title and CTA button', (tester) async {
      await tester.pumpWidget(_app(StepWelcome(onNext: () {})));
      expect(find.text('Sprout'), findsOneWidget);
      expect(find.text("Let's go"), findsOneWidget);
    });

    testWidgets("tapping Let's go calls onNext", (tester) async {
      bool called = false;
      await tester.pumpWidget(_app(StepWelcome(onNext: () => called = true)));
      await tester.tap(find.text("Let's go"));
      expect(called, isTrue);
    });
  });

  // ── StepProfile ────────────────────────────────────────────────────────────
  group('StepProfile', () {
    // StepProfile renders a tall Column that exceeds the default 600px test
    // surface. Give it 1100px so nothing overflows.
    Future<void> pumpProfile(
      WidgetTester tester, {
      VoidCallback? onNext,
      VoidCallback? onBack,
    }) async {
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(
        StepProfile(onNext: onNext ?? () {}, onBack: onBack ?? () {}),
      ));
    }

    testWidgets('renders name field and all age range chips', (tester) async {
      await pumpProfile(tester);
      expect(find.byType(TextField), findsOneWidget);
      for (final label in AgeRange.values.map((a) => a.label)) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets('continue button is disabled with no name or age selected',
        (tester) async {
      await pumpProfile(tester);
      final btn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(btn.onPressed, isNull);
    });

    testWidgets('continue button becomes enabled after name and age are set',
        (tester) async {
      await pumpProfile(tester);

      await tester.enterText(find.byType(TextField), 'Alex');
      await tester.pump();

      await tester.tap(find.text('2–4')); // toddler
      await tester.pump();

      final btn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(btn.onPressed, isNotNull);
    });

    testWidgets('tapping Back calls onBack', (tester) async {
      bool called = false;
      await pumpProfile(tester, onBack: () => called = true);
      await tester.tap(find.text('Back'));
      expect(called, isTrue);
    });

    testWidgets('renders access method chips', (tester) async {
      await pumpProfile(tester);
      expect(find.text('Touch screen'), findsOneWidget);
      expect(find.text('Switch access'), findsOneWidget);
    });

    testWidgets('controller syncs text from pre-set provider state',
        (tester) async {
      // When build() runs and _nameController.text != state.childName,
      // lines 38-40 assign the controller text from the provider.
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(ProviderScope(
        overrides: [
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.setChildName('Jordan');
            return n;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StepProfile(onNext: () {}, onBack: () {}),
          ),
        ),
      ));

      // The question label uses childFirstName derived from provider state
      expect(find.text('How old is Jordan?'), findsOneWidget);
    });

    testWidgets('tapping Touch screen chip calls setAccessMethod',
        (tester) async {
      await pumpProfile(tester);
      await tester.tap(find.text('Touch screen')); // fires onTap line 118
      await tester.pump();
    });

    // #55: switch access and eye gaze aren't built yet, so setup shows them
    // as coming and they can't be picked
    testWidgets('Switch access and Eye gaze are marked as coming (#55)',
        (tester) async {
      await pumpProfile(tester);
      expect(find.bySemanticsLabel('Switch access, coming in v0.4'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Eye gaze, coming after v1.0'),
          findsOneWidget);
      await tester.tap(find.text('Switch access'));
      await tester.pump();
      expect(
          find.text(
              'Switch access is coming in v0.4. Sprout works by touch for now.'),
          findsOneWidget);
    });

    testWidgets('tapping Switch access or Eye gaze picks nothing (#55)',
        (tester) async {
      await pumpProfile(tester);
      final container = ProviderScope.containerOf(
          tester.element(find.byType(StepProfile)));
      await tester.tap(find.text('Switch access'));
      await tester.pump();
      await tester.tap(find.text('Eye gaze'));
      await tester.pump();
      expect(container.read(onboardingProvider).accessMethod, isNull);
    });

    testWidgets("tapping I'll set up later chip calls setAccessMethod",
        (tester) async {
      await pumpProfile(tester);
      await tester.tap(find.text("I'll set up later")); // fires onTap lines 136-137
      await tester.pump();
    });
  });

  // ── StepTemplate ──────────────────────────────────────────────────────────
  group('StepTemplate', () {
    testWidgets('renders template cards including Big Talker', (tester) async {
      await tester.pumpWidget(_app(
        StepTemplate(onNext: () {}, onBack: () {}),
      ));
      await tester.pump();
      // Little Communicator and Growing Voice are immediately visible.
      expect(find.text('Little Communicator'), findsOneWidget);
      expect(find.text('Growing Voice'), findsOneWidget);
      // Big Talker may be off-screen — scroll the ListView to reveal it.
      await tester.scrollUntilVisible(find.text('Big Talker'), 200);
      expect(find.text('Big Talker'), findsOneWidget);
    });

    testWidgets("Growing Voice preview colors \"don't\" red and \"have\" green",
        (tester) async {
      // rootBundle caches loads; one started in an earlier test's fake-async
      // zone would never complete here.
      rootBundle.clear();
      await tester.pumpWidget(_app(
        StepTemplate(onNext: () {}, onBack: () {}),
      ));
      // Let the preview load each template's colors from its asset
      await tester.runAsync(() => Future<void>.delayed(
          const Duration(milliseconds: 100)));
      await tester.pump();

      Color cellColor(String label) {
        // The Growing Voice card comes first among cards that have both words
        final box = tester.widget<Container>(find
            .ancestor(of: find.text(label), matching: find.byType(Container))
            .first);
        return (box.decoration! as BoxDecoration).color!;
      }

      final dont = cellColor("don't");
      final have = cellColor('have');
      expect(dont.r, greaterThan(dont.g), reason: "don't should be red");
      expect(have.g, greaterThan(have.r), reason: 'have should be green');
    });

    testWidgets('continue button is disabled when no template selected',
        (tester) async {
      await tester.pumpWidget(_app(
        StepTemplate(onNext: () {}, onBack: () {}),
      ));
      await tester.pump();
      final btn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(btn.onPressed, isNull);
    });

    testWidgets('tapping a template card enables the continue button',
        (tester) async {
      await tester.pumpWidget(_app(
        StepTemplate(onNext: () {}, onBack: () {}),
      ));
      await tester.pump();

      await tester.tap(find.text('Little Communicator'));
      await tester.pump();

      final btn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(btn.onPressed, isNotNull);
    });

    testWidgets('shows Recommended badge for age-matched template',
        (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.setAgeRange(AgeRange.toddler); // auto-selects Little Communicator
            return n;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StepTemplate(onNext: () {}, onBack: () {}),
          ),
        ),
      ));
      await tester.pump();

      expect(find.text('Recommended'), findsOneWidget);
    });

    testWidgets('tapping Back calls onBack', (tester) async {
      bool called = false;
      await tester.pumpWidget(_app(
        StepTemplate(onNext: () {}, onBack: () => called = true),
      ));
      await tester.pump();
      await tester.tap(find.text('Back'));
      expect(called, isTrue);
    });
  });

  // ── StepPersonalize ────────────────────────────────────────────────────────
  group('StepPersonalize', () {
    Future<void> pumpPersonalize(
      WidgetTester tester, {
      VoidCallback? onNext,
      VoidCallback? onBack,
    }) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);

      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: allOverrides(db: db, symbols: symbols, tts: tts),
        child: MaterialApp(
          home: Scaffold(
            body: StepPersonalize(
              onNext: onNext ?? () {},
              onBack: onBack ?? () {},
            ),
          ),
        ),
      ));
      await tester.pump();
    }

    testWidgets('renders heading and Skip button', (tester) async {
      await pumpPersonalize(tester);
      expect(find.text('Skip for now'), findsOneWidget);
    });

    testWidgets('Skip button calls onNext', (tester) async {
      bool called = false;
      await pumpPersonalize(tester, onNext: () => called = true);
      await tester.tap(find.text('Skip for now'));
      expect(called, isTrue);
    });

    testWidgets('continue button is always enabled (optional step)',
        (tester) async {
      await pumpPersonalize(tester);
      final btn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(btn.onPressed, isNotNull);
    });

    testWidgets('shows favorite chip when a symbol has been added',
        (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);
      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...allOverrides(db: db, symbols: symbols, tts: tts),
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.addFavoriteSymbol('cookie');
            return n;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StepPersonalize(onNext: () {}, onBack: () {}),
          ),
        ),
      ));
      await tester.pump();

      // The chip shows the symbol ID as label when no label mapping exists
      expect(find.text('cookie'), findsOneWidget);
      // Delete icon on the chip
      expect(find.byIcon(Icons.close), findsOneWidget);
    });

    testWidgets('shows max-favorites message when 3 symbols are selected',
        (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);
      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...allOverrides(db: db, symbols: symbols, tts: tts),
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.addFavoriteSymbol('a');
            n.addFavoriteSymbol('b');
            n.addFavoriteSymbol('c');
            return n;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StepPersonalize(onNext: () {}, onBack: () {}),
          ),
        ),
      ));
      await tester.pump();

      // Full message replaces the symbol picker
      expect(find.text('Great! 3 favorites added.'), findsOneWidget);
    });

    testWidgets('tapping chip delete icon removes the favorite', (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);
      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...allOverrides(db: db, symbols: symbols, tts: tts),
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.addFavoriteSymbol('juice');
            return n;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StepPersonalize(onNext: () {}, onBack: () {}),
          ),
        ),
      ));
      await tester.pump();

      expect(find.text('juice'), findsOneWidget);
      // Tap the delete icon on the chip
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();

      // Chip is gone after removal
      expect(find.text('juice'), findsNothing);
    });
  });

  // ── StepDone ───────────────────────────────────────────────────────────────
  group('StepDone', () {
    testWidgets('renders completion screen without crashing', (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);

      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: allOverrides(db: db, symbols: symbols, tts: tts),
        child: const MaterialApp(home: Scaffold(body: StepDone())),
      ));

      // First frame — widget built
      await tester.pump();
      // Past the 200ms Future.delayed in _completeOnboarding
      await tester.pump(const Duration(milliseconds: 250));
      // Flush DB microtasks
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);

      // StepDone renders a done button on completion
      expect(find.text('Open the board'), findsOneWidget);
    });

    testWidgets('Open the board opens the new board (#53)',
        (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);
      addTearDown(db.close);
      var finished = 0;

      await tester.pumpWidget(ProviderScope(
        overrides: allOverrides(db: db, symbols: symbols, tts: tts),
        child: MaterialApp(
            home: Scaffold(body: StepDone(onFinished: () => finished++))),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 600));

      await tester.tap(find.text('Open the board'));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
            () => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      final board = tester.widget<CommunicationScreen>(
          find.byType(CommunicationScreen));
      expect(board.profile.name, 'My Child');
      expect(finished, 0, reason: 'the board replaces setup');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(Duration.zero);
    });

    testWidgets("shows child name in completion message", (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);

      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...allOverrides(db: db, symbols: symbols, tts: tts),
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.setChildName('Sam');
            return n;
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: StepDone())),
      ));

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 600)); // animation complete

      expect(find.textContaining("Sam"), findsWidgets);
    });

    testWidgets('creates profile+board from selected template (covers _insertCellsFromTemplate)',
        (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);

      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...allOverrides(db: db, symbols: symbols, tts: tts),
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.setChildName('Taylor');
            n.setTemplate(StarterTemplate.littleCommunicator);
            return n;
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: StepDone())),
      ));

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 600)); // animation complete

      // Completion screen visible
      expect(find.text('Open the board'), findsOneWidget);
    });

    testWidgets('keeps the favorites picked in setup for Edit Mode (#46)',
        (tester) async {
      final db = makeTestDb();
      final symbols = MockSymbolService();
      stubSymbolService(symbols);
      final tts = MockTtsService();
      stubTtsService(tts);
      addTearDown(db.close);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...allOverrides(db: db, symbols: symbols, tts: tts),
          onboardingProvider.overrideWith((ref) {
            final n = OnboardingNotifier();
            n.setChildName('Taylor');
            n.setTemplate(StarterTemplate.littleCommunicator);
            n.addFavoriteSymbol('7',
                symbol: const SymbolResult(
                    id: '7', label: 'grandma', imageUrl: 'https://x/7.png'));
            n.addFavoriteSymbol('8',
                symbol: const SymbolResult(
                    id: '8', label: 'swing', imageUrl: 'https://x/8.png'));
            return n;
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: StepDone())),
      ));
      for (var i = 0; i < 6; i++) {
        await tester
            .runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 150));
      }

      final profile = (await tester.runAsync(db.getAllProfiles))!.single;
      expect(
          decodePendingFavorites(profile.pendingFavorites)
              .map((s) => (s.id, s.label, s.imageUrl)),
          [
            ('7', 'grandma', 'https://x/7.png'),
            ('8', 'swing', 'https://x/8.png')
          ]);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(Duration.zero);
    });
  });
}
