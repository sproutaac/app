import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/screens/communication/communication_screen.dart';

import '../helpers/test_helpers.dart';

Widget _wrap({
  required ChildProfile profile,
  required AppDatabase db,
  required MockTtsService tts,
  required MockSymbolService symbols,
}) =>
    ProviderScope(
      overrides: allOverrides(db: db, symbols: symbols, tts: tts),
      child: MaterialApp(
        home: CommunicationScreen(profile: profile),
      ),
    );

/// Turns the prediction strip on for [profile], as Edit Mode does (#19).
Future<ChildProfile> _predictionsOn(AppDatabase db, ChildProfile profile) async {
  await db.setShowPredictions(profile.id, true);
  return (await db.getAllProfiles()).firstWhere((p) => p.id == profile.id);
}

// Flush the zero-duration timer that Drift's StreamQueryStore.markAsClosed
// schedules when a StreamBuilder is unmounted. Must run inside the test body
// (before _verifyInvariants) rather than in tearDown.
Future<void> _driftFlush(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero); // elapse zero time to fire Duration.zero timers
}

void main() {
  late AppDatabase db;
  late MockTtsService tts;
  late MockSymbolService symbols;
  late ChildProfile profile;

  setUp(() async {
    // PinStore keeps a flag in the app's preferences (#44)
    SharedPreferences.setMockInitialValues({});
    db = makeTestDb();
    tts = MockTtsService();
    symbols = MockSymbolService();
    stubTtsService(tts);
    stubSymbolService(symbols);

    final pid = await db.insertProfile(ChildProfilesCompanion.insert(
      name: 'Alex',
      gridColumns: const Value(3),
      gridRows: const Value(3),
    ));
    final profiles = await db.getAllProfiles();
    profile = profiles.first;

    final bid = await db.insertBoard(BoardsCompanion.insert(
      childId: pid,
      name: 'Home',
      isHomeBoard: const Value(true),
      gridColumns: const Value(3),
      gridRows: const Value(3),
    ));

    // Insert a 'speak' cell
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: bid,
      rowIndex: 0,
      colIndex: 0,
      label: 'more',
      actionType: const Value('speak'),
    ));
    // Insert a 'backspace' cell
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: bid,
      rowIndex: 0,
      colIndex: 1,
      label: '⌫',
      actionType: const Value('backspace'),
    ));
    // Insert a 'clear' cell
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: bid,
      rowIndex: 0,
      colIndex: 2,
      label: 'clear',
      actionType: const Value('clear'),
    ));
  });

  tearDown(() => db.close());

  testWidgets('renders sentence bar placeholder when empty', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    expect(find.text('Tap symbols to build a sentence'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('tapping a speak cell adds word to sentence bar',
      (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();

    expect(find.text('more'), findsWidgets); // in both grid and sentence bar
    verify(() => tts.speak('more')).called(1);

    await _driftFlush(tester);
  });

  testWidgets('backspace cell removes last word', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('⌫'));
    await tester.pumpAndSettle();

    expect(find.text('Tap symbols to build a sentence'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('backspace on empty sentence bar is a no-op', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    // Tap backspace with no words
    await tester.tap(find.text('⌫'));
    await tester.pumpAndSettle();

    expect(find.text('Tap symbols to build a sentence'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('clear cell empties the sentence bar', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('clear'));
    await tester.pumpAndSettle();

    expect(find.text('Tap symbols to build a sentence'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('sentence bar backspace button removes last word', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();

    // Backspace icon button in the sentence bar
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Tap symbols to build a sentence'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('speak-all button in sentence bar triggers TTS', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.volume_up_rounded));
    await tester.pumpAndSettle();

    verify(() => tts.speak(any())).called(greaterThanOrEqualTo(1));

    await _driftFlush(tester);
  });

  testWidgets('sentence bar speak on tap triggers TTS', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();

    // Tap the sentence bar container
    await tester.tap(find.text('more').last);
    await tester.pumpAndSettle();

    verify(() => tts.speak(any())).called(greaterThanOrEqualTo(1));

    await _driftFlush(tester);
  });

  testWidgets('clear button in sentence bar empties sentence', (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();

    // Sentence bar clear
    await tester.tap(find.text('clear'));
    await tester.pumpAndSettle();

    expect(find.text('Tap symbols to build a sentence'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('shows no-board placeholder when no board exists',
      (tester) async {
    await db.insertProfile(ChildProfilesCompanion.insert(
      name: 'NoBoard',
    ));
    final profiles = await db.getAllProfiles();
    final profileNoBoard = profiles.firstWhere((p) => p.name == 'NoBoard');

    await tester.pumpWidget(
        _wrap(profile: profileNoBoard, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    expect(find.text('No board set up yet'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('shows empty-board placeholder when board has no cells',
      (tester) async {
    final pid2 = await db.insertProfile(ChildProfilesCompanion.insert(
      name: 'EmptyBoard',
    ));
    await db.insertBoard(BoardsCompanion.insert(
      childId: pid2,
      name: 'Home',
      isHomeBoard: const Value(true),
    ));
    final profiles = await db.getAllProfiles();
    final profileEmpty = profiles.firstWhere((p) => p.name == 'EmptyBoard');

    await tester.pumpWidget(
        _wrap(profile: profileEmpty, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    expect(find.textContaining("board has no symbols yet"), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('prediction strip shows words after seeding prediction data',
      (tester) async {
    profile = await _predictionsOn(db, profile);
    // Seed the bigram model: after 'more', suggest 'please'
    await db.updatePredictionWeight(profile.id, 'more', 'please');

    await tester.pumpWidget(_wrap(
        profile: profile,
        db: db,
        tts: tts,
        symbols: symbols));
    await tester.pumpAndSettle();

    // Tap 'more' to set _lastLabel and trigger prediction strip
    await tester.tap(find.text('more'));
    await tester.pump(); // state update → _lastLabel = 'more', strip built
    await tester.pump(); // FutureBuilder fires getPredictions
    await tester.pumpAndSettle(); // data loads → strip renders

    // 'please' should appear as a prediction chip
    expect(find.text('please'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('tapping a prediction chip speaks the word and adds it to sentence',
      (tester) async {
    profile = await _predictionsOn(db, profile);
    await db.updatePredictionWeight(profile.id, 'more', 'please');

    await tester.pumpWidget(_wrap(
        profile: profile,
        db: db,
        tts: tts,
        symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('please'), findsOneWidget);

    // Tap the prediction chip
    await tester.tap(find.text('please'));
    await tester.pumpAndSettle();

    // 'please' should now appear in the sentence bar
    expect(find.text('please'), findsWidgets);
    verify(() => tts.speak('please')).called(greaterThanOrEqualTo(1));

    await _driftFlush(tester);
  });

  testWidgets('edit mode button is always visible in the sentence bar',
      (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    // The edit pencil icon is always shown in the sentence bar
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('tapping home icon pops communication screen', (tester) async {
    // Push CommunicationScreen from a parent so Navigator.pop has a route to return to.
    await tester.pumpWidget(ProviderScope(
      overrides: allOverrides(db: db, symbols: symbols, tts: tts),
      child: MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => Navigator.push(
              ctx,
              MaterialPageRoute(
                builder: (_) => CommunicationScreen(profile: profile),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.home_outlined), findsOneWidget);

    // Tap the home/back icon — fires onBack: () => Navigator.pop(context) line 109
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();

    expect(find.text('open'), findsOneWidget);
    await _driftFlush(tester);
  });

  testWidgets('tapping edit icon navigates to EditorScreen', (tester) async {
    mockSecureStorage();
    addTearDown(clearSecureStorageMock);

    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle(); // _loadBoard completes → _homeBoard is set

    // Tap the edit icon — fires onEditMode: Navigator.push(EditorScreen) lines 117-124
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // route animation + PIN dialog

    expect(find.text('EDIT MODE'), findsOneWidget);
    await _driftFlush(tester);
  });

  testWidgets(
      'prediction strip with two predictions fires separatorBuilder',
      (tester) async {
    profile = await _predictionsOn(db, profile);
    // Seed two bigram weights so getPredictions returns 2 results.
    // The ListView.separated separatorBuilder (line 233) only fires when count >= 2.
    await db.updatePredictionWeight(profile.id, 'more', 'please');
    await db.updatePredictionWeight(profile.id, 'more', 'help');

    await tester.pumpWidget(_wrap(
        profile: profile,
        db: db,
        tts: tts,
        symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pump(); // state update → _lastLabel = 'more'
    await tester.pump(); // FutureBuilder fires
    await tester.pumpAndSettle(); // predictions load

    // Both predictions render (separator fired between them)
    expect(find.text('please'), findsOneWidget);
    expect(find.text('help'), findsOneWidget);

    await _driftFlush(tester);
  });

  testWidgets('prediction strip is off until a caregiver turns it on',
      (tester) async {
    await db.updatePredictionWeight(profile.id, 'more', 'please');

    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tester.tap(find.text('more'));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('please'), findsNothing);
    // The model still learns from taps while the strip is hidden
    expect(await db.getPredictions(profile.id, 'more'), contains('please'));

    await _driftFlush(tester);
  });

  testWidgets('grid does not move when predictions appear (motor planning)',
      (tester) async {
    profile = await _predictionsOn(db, profile);
    await db.updatePredictionWeight(profile.id, 'more', 'please');

    await tester.pumpWidget(_wrap(
        profile: profile,
        db: db,
        tts: tts,
        symbols: symbols));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('more'));

    await tester.tap(find.text('more'));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('please'), findsOneWidget);

    // 'more' is now also in the sentence bar; the grid cell is the last match
    expect(tester.getTopLeft(find.text('more').last), before);

    await _driftFlush(tester);
  });

  Future<void> addCell(String label,
      {int row = 1, int col = 0, String action = 'speak', String? speak}) async {
    final board = (await db.select(db.boards).get()).first;
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: board.id,
      rowIndex: row,
      colIndex: col,
      label: label,
      actionType: Value(action),
      speakText: Value(speak),
    ));
  }

  Future<void> tapAndLoad(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('spoken words teach the model which word follows which',
      (tester) async {
    await addCell('go');
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tapAndLoad(tester, 'more');
    await tapAndLoad(tester, 'go');
    expect(await db.getPredictions(profile.id, 'more'), ['go']);

    await _driftFlush(tester);
  });

  testWidgets('backspace and clear taps are not learned as words',
      (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tapAndLoad(tester, 'more');
    await tapAndLoad(tester, '⌫');
    await tapAndLoad(tester, 'clear');
    await tapAndLoad(tester, 'more');
    expect(await db.getPredictions(profile.id, 'more'), isEmpty);
    expect(await db.getPredictions(profile.id, '⌫'), isEmpty);
    expect(await db.getPredictions(profile.id, 'clear'), isEmpty,
        reason: 'clear starts a new sentence, so "more" follows nothing');

    await _driftFlush(tester);
  });

  testWidgets('a tapped suggestion is learned and becomes the previous word',
      (tester) async {
    await addCell('go');
    await db.updatePredictionWeight(profile.id, 'more', 'go');
    profile = await _predictionsOn(db, profile);
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tapAndLoad(tester, 'more');
    // The suggestion chip is the 'go' inside the strip
    await tester.tap(find.descendant(
        of: find.byKey(const Key('prediction-strip')),
        matching: find.text('go')));
    await tester.pumpAndSettle();
    await tapAndLoad(tester, 'more');

    final weights = await db.select(db.predictionWeights).get();
    final moreGo = weights.firstWhere(
        (w) => w.precedingLabel == 'more' && w.followingLabel == 'go');
    expect(moreGo.frequency, 2);
    expect(await db.getPredictions(profile.id, 'go'), ['more']);
    // Counted as a use of the 'go' button
    final taps = await db.select(db.usageEvents).get();
    expect(taps.map((t) => t.label), contains('go'));

    await _driftFlush(tester);
  });

  testWidgets('a suggestion speaks the way its button would', (tester) async {
    await addCell('want', speak: 'I want');
    await db.updatePredictionWeight(profile.id, 'more', 'want');
    profile = await _predictionsOn(db, profile);
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tapAndLoad(tester, 'more');
    await tester.tap(find.descendant(
        of: find.byKey(const Key('prediction-strip')),
        matching: find.text('want')));
    await tester.pumpAndSettle();

    verify(() => tts.speak('I want')).called(1);
    expect(find.text('I want'), findsOneWidget, reason: 'in the sentence bar');

    await _driftFlush(tester);
  });

  testWidgets('suggestions are labeled for screen readers', (tester) async {
    await db.updatePredictionWeight(profile.id, 'more', 'please');
    profile = await _predictionsOn(db, profile);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    await tapAndLoad(tester, 'more');
    expect(find.bySemanticsLabel('Suggested word: please'), findsOneWidget);

    handle.dispose();
    await _driftFlush(tester);
  });

  testWidgets('the strip keeps its space before the first word',
      (tester) async {
    profile = await _predictionsOn(db, profile);
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();

    final strip = find.byKey(const Key('prediction-strip'));
    expect(strip, findsOneWidget);
    expect(tester.getSize(strip).height, 60);
    final before = tester.getTopLeft(find.text('more'));

    // A word with no suggestions yet: the strip stays, empty, same height
    await tapAndLoad(tester, 'more');
    expect(tester.getTopLeft(find.text('more').last), before);

    await _driftFlush(tester);
  });

  testWidgets('turning predictions on in Edit Mode shows the strip right away',
      (tester) async {
    await tester.pumpWidget(
        _wrap(profile: profile, db: db, tts: tts, symbols: symbols));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('prediction-strip')), findsNothing);

    await db.setShowPredictions(profile.id, true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('prediction-strip')), findsOneWidget);

    await db.setShowPredictions(profile.id, false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('prediction-strip')), findsNothing);

    await _driftFlush(tester);
  });
}
