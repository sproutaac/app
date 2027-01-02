import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/services/tts_service.dart';
import 'package:sprout_aac/widgets/grid/communication_grid.dart';

import '../helpers/test_helpers.dart';

Widget _wrap({
  required List<BoardCell> cells,
  required AppDatabase db,
  required MockTtsService tts,
  required int childId,
  void Function(BoardCell)? onNavigate,
  void Function(BoardCell)? onCellTapped,
  int columns = 3,
  int rows = 3,
  String accessMethod = 'touch',
  bool scanningEnabled = false,
}) =>
    ProviderScope(
      overrides: [ttsServiceProvider.overrideWithValue(tts)],
      child: MaterialApp(
        home: Scaffold(
          body: CommunicationGrid(
            cells: cells,
            gridColumns: columns,
            gridRows: rows,
            childId: childId,
            db: db,
            accessMethod: accessMethod,
            scanSpeedMs: 100,
            scanningEnabled: scanningEnabled,
            onNavigate: onNavigate,
            onCellTapped: onCellTapped,
          ),
        ),
      ),
    );

void main() {
  late AppDatabase db;
  late MockTtsService tts;
  late int childId;
  late int boardId;

  setUp(() async {
    db = makeTestDb();
    tts = MockTtsService();
    stubTtsService(tts);

    childId = await db.insertProfile(ChildProfilesCompanion.insert(
      name: 'Alex',
      gridColumns: const Value(3),
      gridRows: const Value(3),
    ));
    boardId = await db.insertBoard(BoardsCompanion.insert(
      childId: childId,
      name: 'Home',
      isHomeBoard: const Value(true),
      gridColumns: const Value(3),
      gridRows: const Value(3),
    ));
  });

  tearDown(() => db.close());

  // Use getCellsForBoard (.get()) instead of watchCellsForBoard (.watch().first)
  // because .watch().first hangs inside FakeAsync: the stream's initial
  // emission goes through Drift's timer-based scheduler which FakeAsync
  // never advances. .get() resolves via microtask and works correctly.
  Future<List<BoardCell>> loadCells() =>
      db.getCellsForBoard(boardId);

  // CommunicationGrid uses AnimatedContainer (duration 150ms) and
  // AnimationController inside each cell. pumpAndSettle never settles
  // because the implicit animation controller keeps scheduling frames.
  // pump() (one frame) is sufficient: the grid has no async initialisation.

  testWidgets('renders cell labels', (tester) async {
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: boardId,
      rowIndex: 0,
      colIndex: 0,
      label: 'more',
    ));

    await tester.pumpWidget(
        _wrap(cells: await loadCells(), db: db, tts: tts, childId: childId));
    await tester.pump();

    expect(find.text('more'), findsOneWidget);
  });

  testWidgets('tapping a speak cell triggers TTS', (tester) async {
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: boardId,
      rowIndex: 0,
      colIndex: 0,
      label: 'more',
      actionType: const Value('speak'),
    ));

    await tester.pumpWidget(
        _wrap(cells: await loadCells(), db: db, tts: tts, childId: childId));
    await tester.pump();

    await tester.tap(find.text('more'));
    await tester.pump();

    verify(() => tts.speak('more')).called(1);
  });

  testWidgets('speak cell with speakText override speaks the override',
      (tester) async {
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: boardId,
      rowIndex: 0,
      colIndex: 0,
      label: 'more',
      actionType: const Value('speak'),
      speakText: const Value('I want more'),
    ));

    await tester.pumpWidget(
        _wrap(cells: await loadCells(), db: db, tts: tts, childId: childId));
    await tester.pump();

    await tester.tap(find.text('more'));
    await tester.pump();

    verify(() => tts.speak('I want more')).called(1);
  });

  testWidgets('tapping a navigate cell calls onNavigate', (tester) async {
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: boardId,
      rowIndex: 0,
      colIndex: 0,
      label: 'food',
      actionType: const Value('navigate'),
    ));

    BoardCell? navigated;
    await tester.pumpWidget(_wrap(
      cells: await loadCells(),
      db: db,
      tts: tts,
      childId: childId,
      onNavigate: (c) => navigated = c,
    ));
    await tester.pump();

    await tester.tap(find.text('food'));
    await tester.pump();

    expect(navigated, isNotNull);
    expect(navigated!.label, 'food');
  });

  testWidgets('tapping a backspace cell calls onCellTapped', (tester) async {
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: boardId,
      rowIndex: 0,
      colIndex: 0,
      label: '⌫',
      actionType: const Value('backspace'),
    ));

    BoardCell? tapped;
    await tester.pumpWidget(_wrap(
      cells: await loadCells(),
      db: db,
      tts: tts,
      childId: childId,
      onCellTapped: (c) => tapped = c,
    ));
    await tester.pump();

    await tester.tap(find.text('⌫'));
    await tester.pump();

    expect(tapped, isNotNull);
    expect(tapped!.actionType, 'backspace');
  });

  testWidgets('tapping a clear cell calls onCellTapped', (tester) async {
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: boardId,
      rowIndex: 0,
      colIndex: 0,
      label: 'clear',
      actionType: const Value('clear'),
    ));

    BoardCell? tapped;
    await tester.pumpWidget(_wrap(
      cells: await loadCells(),
      db: db,
      tts: tts,
      childId: childId,
      onCellTapped: (c) => tapped = c,
    ));
    await tester.pump();

    await tester.tap(find.text('clear'));
    await tester.pump();

    expect(tapped, isNotNull);
    expect(tapped!.actionType, 'clear');
  });

  testWidgets('invisible cell is not rendered', (tester) async {
    await db.upsertCell(BoardCellsCompanion.insert(
      boardId: boardId,
      rowIndex: 0,
      colIndex: 0,
      label: 'hidden',
      isVisible: const Value(false),
    ));

    await tester.pumpWidget(
        _wrap(cells: await loadCells(), db: db, tts: tts, childId: childId));
    await tester.pump();

    expect(find.text('hidden'), findsNothing);
  });

  // ── Switch scanning (#21, #55) ──────────────────────────────────────────
  // The 2 × 2 board suggested on #21: visible cards at (0,0) and (1,0), a
  // hidden card at (0,1) and an empty slot at (1,1), as (row, column).

  /// The label of the highlighted button, or null if none is
  String? highlighted(WidgetTester tester) {
    final selected = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true);
    if (selected.evaluate().isEmpty) return null;
    return tester.widget<Semantics>(selected.first).properties.label;
  }

  Future<void> addScanBoard({bool hideAll = false}) async {
    await db.upsertCell(BoardCellsCompanion.insert(
        boardId: boardId, rowIndex: 0, colIndex: 0, label: 'first',
        isVisible: Value(!hideAll)));
    await db.upsertCell(BoardCellsCompanion.insert(
        boardId: boardId, rowIndex: 0, colIndex: 1, label: 'hidden',
        isVisible: const Value(false)));
    await db.upsertCell(BoardCellsCompanion.insert(
        boardId: boardId, rowIndex: 1, colIndex: 0, label: 'second',
        isVisible: Value(!hideAll)));
  }

  testWidgets('scan only lands on visible buttons, in reading order (#21)',
      (tester) async {
    await addScanBoard();
    await tester.pumpWidget(_wrap(
        cells: await loadCells(), db: db, tts: tts, childId: childId,
        columns: 2, rows: 2,
        accessMethod: 'switch_single', scanningEnabled: true));
    await tester.pump();

    final seen = <String?>[highlighted(tester)];
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      seen.add(highlighted(tester));
    }
    expect(seen, ['first', 'second', 'first', 'second', 'first', 'second']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a board with nothing visible scans without throwing (#55)',
      (tester) async {
    await addScanBoard(hideAll: true);
    await tester.pumpWidget(_wrap(
        cells: await loadCells(), db: db, tts: tts, childId: childId,
        columns: 2, rows: 2,
        accessMethod: 'switch_single', scanningEnabled: true));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(highlighted(tester), isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an empty board scans without throwing (#55)', (tester) async {
    await tester.pumpWidget(_wrap(
        cells: const [], db: db, tts: tts, childId: childId,
        columns: 2, rows: 2,
        accessMethod: 'switch_single', scanningEnabled: true));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a switch profile does not scan until switches work (#55)',
      (tester) async {
    await addScanBoard();
    await tester.pumpWidget(_wrap(
        cells: await loadCells(), db: db, tts: tts, childId: childId,
        columns: 2, rows: 2, accessMethod: 'switch_single'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(highlighted(tester), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
