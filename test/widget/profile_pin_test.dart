// profile_pin_test.dart — a PIN for each profile (#52): chosen in setup,
// changed in Edit Mode, needed to delete a profile from the home screen.

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/main.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/onboarding/onboarding.dart';
import 'package:sprout_aac/screens/editor/editor_screen.dart';
import 'package:sprout_aac/screens/home/profile_selection_screen.dart';
import 'package:sprout_aac/services/pin_store.dart';

import '../helpers/test_helpers.dart';

void main() {
  late AppDatabase db;
  late int alexId, samId;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockSecureStorage();
  });
  tearDown(clearSecureStorageMock);

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finish(WidgetTester t) async {
    await t.pump(const Duration(seconds: 6));
    await t.pumpWidget(const SizedBox());
    await t.pump(Duration.zero);
    await t.runAsync(db.close);
  }

  /// Two profiles, Alex (PIN 1111) and Sam (PIN 2222)
  Future<PinStore> twoProfiles(WidgetTester t) async {
    db = makeTestDb();
    final pins =
        PinStore(backend: _Memory(), legacy: _Memory(), prefs: _Memory());
    await t.runAsync(() async {
      for (final (name, pin) in [('Alex', '1111'), ('Sam', '2222')]) {
        final id =
            await db.insertProfile(ChildProfilesCompanion.insert(name: name));
        await db.insertBoard(BoardsCompanion.insert(
            childId: id, name: 'Home', isHomeBoard: const Value(true)));
        await db.upsertCell(BoardCellsCompanion.insert(
            boardId: (await db.select(db.boards).get()).last.id,
            rowIndex: 0,
            colIndex: 0,
            label: 'more'));
        await db.updatePredictionWeight(id, 'more', 'go');
        await pins.setPin(id, pin);
        if (name == 'Alex') {
          alexId = id;
        } else {
          samId = id;
        }
      }
    });
    return pins;
  }

  Widget app(PinStore pins, Widget home) => ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          pinStoreProvider.overrideWithValue(pins),
        ],
        child: MaterialApp(home: home),
      );

  group('deleting a profile from the home screen', () {
    Future<void> startDelete(WidgetTester t) async {
      await t.tap(find.byTooltip('Options for Alex'));
      await t.pump(); // the menu ignores taps until it has opened
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text("Delete Alex's profile"));
      await settle(t);
    }

    testWidgets("needs that profile's PIN, then a confirmation", (t) async {
      final pins = await twoProfiles(t);
      await t.pumpWidget(app(pins, const ProfileSelectionScreen()));
      await settle(t);
      await startDelete(t);
      expect(find.text("Enter Alex's PIN to delete this profile."),
          findsOneWidget);

      // Sam's PIN doesn't delete Alex
      await t.enterText(find.byType(TextField), '2222');
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(find.text('Incorrect PIN'), findsOneWidget);

      await t.enterText(find.byType(TextField), '1111');
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(find.text("Delete Alex's profile?"), findsOneWidget);
      await t.tap(find.text('Delete'));
      await settle(t);

      final left = (await t.runAsync(db.getAllProfiles))!;
      expect(left.map((p) => p.name), ['Sam']);
      // Alex's boards, buttons and word history are gone; Sam's stay
      final boards = (await t.runAsync(() => db.select(db.boards).get()))!;
      expect(boards.map((b) => b.childId), [samId]);
      final cells = (await t.runAsync(() => db.select(db.boardCells).get()))!;
      expect(cells.map((c) => c.boardId), [boards.single.id]);
      expect(
          await t.runAsync(() => db.getPredictions(alexId, 'more')), isEmpty);
      expect(await t.runAsync(() => pins.hasPin(alexId)), isFalse);
      expect(await t.runAsync(() => pins.verify(samId, '2222')), isTrue);
      expect(find.text("Deleted Alex's profile"), findsOneWidget);
      await finish(t);
    });

    testWidgets('Cancel at either step keeps the profile', (t) async {
      final pins = await twoProfiles(t);
      await t.pumpWidget(app(pins, const ProfileSelectionScreen()));
      await settle(t);
      await startDelete(t);
      await t.tap(find.text('Cancel'));
      await settle(t);

      await startDelete(t);
      await t.enterText(find.byType(TextField), '1111');
      await t.tap(find.text('Continue'));
      await settle(t);
      await t.tap(find.text('Cancel'));
      await settle(t);
      expect((await t.runAsync(db.getAllProfiles))!.length, 2);
      await finish(t);
    });
  });

  testWidgets("Edit Mode opens with this profile's PIN and can change it",
      (t) async {
    final pins = await twoProfiles(t);
    final alex = (await t.runAsync(db.getAllProfiles))!.first;
    final board = (await t.runAsync(() => db.select(db.boards).get()))!.first;
    await t.pumpWidget(app(pins, EditorScreen(board: board, profile: alex)));
    await t.pump(const Duration(milliseconds: 300));

    // Sam's PIN doesn't open Alex's board
    await t.enterText(find.byType(TextField), '2222');
    await t.tap(find.text('Unlock'));
    await settle(t);
    expect(find.text('Incorrect PIN'), findsOneWidget);
    await t.enterText(find.byType(TextField), '1111');
    await t.tap(find.text('Unlock'));
    await settle(t);

    await t.tap(find.byTooltip('More options'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Change PIN for Alex'));
    await t.pump(const Duration(milliseconds: 300));
    // Not the PIN it already has
    await t.enterText(find.byKey(const Key('pin-field')), '1111');
    await t.enterText(find.byKey(const Key('pin-confirm-field')), '1111');
    await t.tap(find.widgetWithText(ElevatedButton, 'Change PIN'));
    await settle(t);
    expect(find.text('That is already the PIN. Choose a new one.'),
        findsOneWidget);

    await t.enterText(find.byKey(const Key('pin-field')), '4444');
    await t.enterText(find.byKey(const Key('pin-confirm-field')), '4445');
    await t.tap(find.widgetWithText(ElevatedButton, 'Change PIN'));
    await t.pump();
    expect(find.text("PINs don't match"), findsOneWidget);
    await t.enterText(find.byKey(const Key('pin-confirm-field')), '4444');
    await t.tap(find.widgetWithText(ElevatedButton, 'Change PIN'));
    await settle(t);

    expect(find.text('PIN changed for Alex'), findsOneWidget);
    expect(await t.runAsync(() => pins.verify(alexId, '4444')), isTrue);
    expect(await t.runAsync(() => pins.verify(alexId, '1111')), isFalse);
    expect(await t.runAsync(() => pins.verify(samId, '2222')), isTrue);
    await finish(t);
  });

  testWidgets('setup asks for a PIN before the board is made', (t) async {
    db = makeTestDb();
    late ProviderContainer container;
    var next = 0;
    await t.pumpWidget(ProviderScope(
      child: Consumer(builder: (context, ref, _) {
        container = ProviderScope.containerOf(context);
        return MaterialApp(
          home: Scaffold(body: StepPin(onNext: () => next++, onBack: () {})),
        );
      }),
    ));
    await t.pump();
    final button = find.widgetWithText(FilledButton, 'Continue');
    bool enabled() => t.widget<FilledButton>(button).onPressed != null;
    expect(enabled(), isFalse);

    await t.enterText(find.byKey(const Key('pin-field')), '1234');
    await t.enterText(find.byKey(const Key('pin-confirm-field')), '1235');
    await t.pump();
    expect(enabled(), isFalse, reason: "they don't match");

    await t.enterText(find.byKey(const Key('pin-confirm-field')), '1234');
    await t.pump();
    expect(enabled(), isTrue);
    await t.tap(button);
    await t.pump();
    expect(next, 1);
    expect(container.read(onboardingProvider).pin, '1234');
    await t.runAsync(db.close);
  });
}

class _Memory implements PinBackend {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}
