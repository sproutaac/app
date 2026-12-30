import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/screens/home/profile_selection_screen.dart';
import 'package:sprout_aac/onboarding/onboarding.dart';

import '../helpers/test_helpers.dart';

Widget _wrap(AppDatabase db) => ProviderScope(
      overrides: dbOverride(db),
      child: const MaterialApp(home: ProfileSelectionScreen()),
    );

// Flush the zero-duration timer that Drift's StreamQueryStore.markAsClosed
// schedules when a StreamBuilder is unmounted. Must run inside the test body
// (before _verifyInvariants) rather than in tearDown.
Future<void> _driftFlush(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester
      .pump(Duration.zero); // elapse zero time to fire Duration.zero timers
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = makeTestDb();
    // Profile PINs (#52) go through PinStore
    SharedPreferences.setMockInitialValues({});
    mockSecureStorage();
  });
  tearDown(() {
    clearSecureStorageMock();
    return db.close();
  });

  testWidgets('shows empty-state when no profiles exist', (tester) async {
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Sprout'), findsOneWidget);
    expect(find.text('Create First Profile'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('shows profiles when they exist', (tester) async {
    await db.insertProfile(ChildProfilesCompanion.insert(name: 'Alex'));

    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    expect(find.text('Alex'), findsOneWidget);
    expect(find.text('3×3 grid'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('shows Add Child card alongside existing profiles',
      (tester) async {
    await db.insertProfile(ChildProfilesCompanion.insert(name: 'Sam'));

    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    expect(find.text('Add Child'), findsOneWidget);

    await _driftFlush(tester);
  });

  // Adding a profile goes through setup, like first run (#53)
  testWidgets('Create First Profile opens setup', (tester) async {
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create First Profile'));
    await tester.pumpAndSettle();

    expect(find.byType(StepWelcome), findsOneWidget);
    expect(find.text('Restore from a backup'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('Add Child opens setup; closing it on Welcome goes back home',
      (tester) async {
    await db.insertProfile(ChildProfilesCompanion.insert(name: 'Alex'));
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Child'));
    await tester.pumpAndSettle();
    expect(find.byType(StepWelcome), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-setup')));
    await tester.pumpAndSettle();
    expect(find.byType(StepWelcome), findsNothing);
    expect(find.text('Alex'), findsOneWidget);
    expect((await db.getAllProfiles()).length, 1);

    await _driftFlush(tester);
  });

  testWidgets('leaving setup partway asks first', (tester) async {
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create First Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Let's go"));
    await tester.pumpAndSettle();
    expect(find.byType(StepProfile), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-setup')));
    await tester.pumpAndSettle();
    expect(find.text('Stop adding this profile?'), findsOneWidget);
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(find.byType(StepProfile), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-setup')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.byType(StepProfile), findsNothing);
    expect(find.text('Create First Profile'), findsOneWidget);
    expect(await db.getAllProfiles(), isEmpty);

    await _driftFlush(tester);
  });

  testWidgets('setup opened again starts from blank answers', (tester) async {
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create First Profile'));
    await tester.pumpAndSettle();
    final container =
        ProviderScope.containerOf(tester.element(find.byType(StepWelcome)));
    container.read(onboardingProvider.notifier).setChildName('Old');
    await tester.tap(find.byKey(const Key('cancel-setup')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create First Profile'));
    await tester.pumpAndSettle();
    expect(container.read(onboardingProvider).childName, '');

    await _driftFlush(tester);
  });

  testWidgets('tapping a profile card navigates to CommunicationScreen',
      (tester) async {
    await db.insertProfile(ChildProfilesCompanion.insert(name: 'Alex'));

    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();

    // CommunicationScreen has no distinct text we can easily find without
    // mocking TTS, but we can verify navigation happened (ProfileSelection gone).
    expect(find.text('Who is communicating today?'), findsNothing);

    await _driftFlush(tester);
  });
}
