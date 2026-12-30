// editor_arrange_test.dart — in Edit Mode: moving and swapping buttons (#45)
// and putting the favorites from setup on the board (#46), by dragging and
// by tapping (the way that needs no dragging), with Undo.

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/main.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/models/pending_favorites.dart';
import 'package:sprout_aac/screens/editor/editor_screen.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sprout_aac/services/card_style.dart';
import 'package:sprout_aac/services/symbol_service.dart';
import 'package:sprout_aac/widgets/symbol/symbol_picker.dart';

import '../helpers/test_helpers.dart';

// No picture address: a placed button would otherwise load it through the
// image cache, which needs plugins that tests don't have
const pizza = SymbolResult(id: '11', label: 'pizza', imageUrl: '');
const dog = SymbolResult(id: '22', label: 'dog', imageUrl: '');

void main() {
  late AppDatabase db;
  late int profileId;
  late Board board;

  // Load the starter boards (for new buttons' colors) once, outside the
  // tests' fake clock
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CardStyler.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockSecureStorage(storedPin: '1234');
  });
  tearDown(clearSecureStorageMock);

  Finder slot(int r, int c) => find.byKey(ValueKey('slot-${r}_$c'));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<Map<String, String>> layout(WidgetTester t) async {
    final cells = await t.runAsync(() => db.getCellsForBoard(board.id));
    return {for (final c in cells!) '${c.rowIndex},${c.colIndex}': c.label};
  }

  Future<List<String>> pending(WidgetTester t) async {
    final p = await t.runAsync(() => db.getAllProfiles());
    return [
      for (final s in decodePendingFavorites(p!.single.pendingFavorites))
        s.label
    ];
  }

  /// Opens Edit Mode on a 3×3 board: want · go · (empty) / eat · … / …
  Future<void> open(WidgetTester t,
      {List<SymbolResult> favorites = const []}) async {
    db = makeTestDb();
    await t.runAsync(() async {
      profileId = await db.insertProfile(ChildProfilesCompanion.insert(
        name: 'Alex',
        pendingFavorites: Value(encodePendingFavorites(favorites)),
      ));
      final bid = await db.insertBoard(BoardsCompanion.insert(
          childId: profileId, name: 'Home', isHomeBoard: const Value(true)));
      for (final (r, c, label) in [
        (0, 0, 'want'),
        (0, 1, 'go'),
        (1, 0, 'eat')
      ]) {
        await db.upsertCell(BoardCellsCompanion.insert(
            boardId: bid, rowIndex: r, colIndex: c, label: label));
      }
      board = (await db.watchBoardsForChild(profileId).first).first;
    });
    final profile = (await t.runAsync(() => db.getAllProfiles()))!.single;
    final symbols = MockSymbolService();
    stubSymbolService(symbols);
    when(() => symbols.search('pizza')).thenAnswer((_) async => const [
          AacSymbol(
              id: '55',
              label: 'pizza',
              imageUrl: '',
              source: 'arasaac',
              wordType: 2,
              categories: ['traditional dish']),
        ]);
    when(() => symbols.search('run')).thenAnswer((_) async => const [
          AacSymbol(
              id: '66',
              label: 'run',
              imageUrl: '',
              source: 'arasaac',
              wordType: 3),
        ]);
    await t.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        symbolServiceProvider.overrideWithValue(symbols),
      ],
      child: MaterialApp(home: EditorScreen(board: board, profile: profile)),
    ));
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(find.byType(TextField), '1234');
    await t.tap(find.text('Unlock'));
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(Duration.zero);
    await t.runAsync(db.close);
  }

  /// Press and hold, then drag (touch screens; tests run as Android)
  Future<void> holdAndDrag(WidgetTester t, Finder from, Finder to) async {
    final g = await t.startGesture(t.getCenter(from));
    await t.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await g.moveTo(t.getCenter(to));
    await t.pump();
    await g.moveTo(t.getCenter(to) + const Offset(2, 2));
    await t.pump();
    await g.up();
    await t.pump();
    await settle(t);
  }

  group('moving and swapping (#45)', () {
    testWidgets('drag onto a button swaps them; Undo swaps back', (t) async {
      await open(t);
      await holdAndDrag(t, slot(0, 0), slot(0, 1));
      expect(await layout(t), {'0,0': 'go', '0,1': 'want', '1,0': 'eat'});
      expect(find.text('Swapped “want” and “go”'), findsOneWidget);

      await t.tap(find.text('Undo'));
      await settle(t);
      expect(await layout(t), {'0,0': 'want', '0,1': 'go', '1,0': 'eat'});
      await close(t);
    });

    testWidgets('drag onto an empty spot moves it', (t) async {
      await open(t);
      await holdAndDrag(t, slot(1, 0), slot(2, 2));
      expect(await layout(t), {'0,0': 'want', '0,1': 'go', '2,2': 'eat'});
      expect(find.text('Moved “eat”'), findsOneWidget);

      // The message (with its Undo) goes away on its own
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.text('Moved “eat”'), findsNothing);
      await close(t);
    });

    testWidgets('on the Mac, click and drag moves without holding first',
        (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await open(t);
        final g = await t.startGesture(t.getCenter(slot(0, 1)),
            kind: PointerDeviceKind.mouse);
        await g.moveTo(t.getCenter(slot(2, 1)));
        await t.pump();
        await g.moveTo(t.getCenter(slot(2, 1)) + const Offset(2, 2));
        await t.pump();
        await g.up();
        await settle(t);
        expect(await layout(t), {'0,0': 'want', '2,1': 'go', '1,0': 'eat'});

        // A click still opens the button
        await t.tap(slot(0, 0), kind: PointerDeviceKind.mouse);
        await t.pumpAndSettle();
        expect(find.text('Edit Cell'), findsOneWidget);
        await close(t);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('a plain tap still opens the button, nothing moves', (t) async {
      await open(t);
      await t.tap(slot(0, 0));
      await t.pumpAndSettle();
      expect(find.text('Edit Cell'), findsOneWidget);
      expect(await layout(t), {'0,0': 'want', '0,1': 'go', '1,0': 'eat'});
      await close(t);
    });

    testWidgets('"Move or swap" then tap a spot, no dragging needed',
        (t) async {
      await open(t);
      await t.tap(slot(0, 0));
      await t.pumpAndSettle();
      await t.tap(find.text('Move or swap'));
      await t.pumpAndSettle();
      expect(find.text('Tap where “want” should go'), findsOneWidget);

      await t.tap(slot(1, 0));
      await settle(t);
      expect(await layout(t), {'1,0': 'want', '0,1': 'go', '0,0': 'eat'});
      expect(find.text('Swapped “want” and “eat”'), findsOneWidget);
      expect(find.byKey(const Key('placing-banner')), findsNothing);
      await close(t);
    });

    testWidgets('Cancel leaves the board as it was', (t) async {
      await open(t);
      await t.tap(slot(0, 0));
      await t.pumpAndSettle();
      await t.tap(find.text('Move or swap'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pump();
      expect(find.byKey(const Key('placing-banner')), findsNothing);

      // Taps open buttons again instead of placing
      await t.tap(slot(0, 1));
      await t.pumpAndSettle();
      expect(find.text('Edit Cell'), findsOneWidget);
      expect(await layout(t), {'0,0': 'want', '0,1': 'go', '1,0': 'eat'});
      await close(t);
    });
  });

  Future<BoardCell> cellAt(WidgetTester t, int r, int c) async =>
      (await t.runAsync(() => db.getCellsForBoard(board.id)))!
          .firstWhere((x) => x.rowIndex == r && x.colIndex == c);

  Future<void> search(WidgetTester t, String q) async {
    await t.enterText(
        find.descendant(
            of: find.byKey(const Key('add-word-dialog')),
            matching: find.byType(TextField)),
        q);
    await settle(t);
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text(q).last);
    await t.pump(const Duration(milliseconds: 300));
    await settle(t);
  }

  group('Add a word (#48)', () {
    testWidgets('tap an empty spot, search, pick: a ready-made button there',
        (t) async {
      await open(t);
      await t.tap(slot(2, 2));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('add-word-dialog')), findsOneWidget);
      await search(t, 'pizza');

      final c = await cellAt(t, 2, 2);
      expect((c.label, c.symbolId, c.actionType), ('pizza', '55', 'speak'));
      expect(c.backgroundColor, StarterColors.things);
      expect(c.textColor, '#1C1C1A');
      expect(find.text('Added “pizza” to the board'), findsOneWidget);

      await t.tap(find.text('Undo'));
      await settle(t);
      expect(await layout(t), {'0,0': 'want', '0,1': 'go', '1,0': 'eat'});
      await close(t);
    });

    testWidgets('from the bar: search, pick, then tap the spot', (t) async {
      await open(t);
      await t.tap(find.byKey(const Key('add-word')));
      await t.pump(const Duration(milliseconds: 300));
      await search(t, 'run');
      expect(find.text('Tap the spot for “run”'), findsOneWidget);

      // On a button: asks, then replaces it with the new word's look
      await t.tap(slot(1, 0));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Replace “eat” with “run”?'), findsOneWidget);
      await t.tap(find.text('Replace'));
      await settle(t);
      final c = await cellAt(t, 1, 0);
      expect((c.label, c.backgroundColor), ('run', StarterColors.actions));
      await close(t);
    });

    testWidgets('Cancel adds nothing', (t) async {
      await open(t);
      await t.tap(slot(2, 2));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Cancel'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('add-word-dialog')), findsNothing);
      expect(await layout(t), {'0,0': 'want', '0,1': 'go', '1,0': 'eat'});
      await close(t);
    });
  });

  group('favorites from setup (#46)', () {
    testWidgets('no favorites, no tray', (t) async {
      await open(t);
      expect(find.byKey(const Key('favorites-tray')), findsNothing);
      await close(t);
    });

    testWidgets('drag a favorite onto an empty spot adds it', (t) async {
      await open(t, favorites: [pizza, dog]);
      expect(find.byKey(const Key('favorites-tray')), findsOneWidget);

      await holdAndDrag(
          t, find.byKey(const ValueKey('favorite-11')), slot(2, 2));
      expect((await layout(t))['2,2'], 'pizza');
      expect(await pending(t), ['dog']);
      expect(find.text('Added “pizza” to the board'), findsOneWidget);
      expect(find.byKey(const ValueKey('favorite-11')), findsNothing);
      expect(find.byKey(const ValueKey('favorite-22')), findsOneWidget);
      await close(t);
    });

    testWidgets('onto a button asks first; Cancel keeps it, Replace swaps in',
        (t) async {
      await open(t, favorites: [pizza]);
      await holdAndDrag(
          t, find.byKey(const ValueKey('favorite-11')), slot(1, 0));
      expect(find.text('Replace “eat” with “pizza”?'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await settle(t);
      expect((await layout(t))['1,0'], 'eat');
      expect(await pending(t), ['pizza']);

      await holdAndDrag(
          t, find.byKey(const ValueKey('favorite-11')), slot(1, 0));
      await t.tap(find.text('Replace'));
      await settle(t);
      expect((await layout(t))['1,0'], 'pizza');
      expect(await pending(t), isEmpty);
      expect(find.text('Replaced “eat” with “pizza”'), findsOneWidget);
      expect(find.byKey(const Key('favorites-tray')), findsNothing,
          reason: 'the tray goes once every favorite is placed');

      // Undo brings the word back and the favorite back to the tray
      await t.tap(find.text('Undo'));
      await settle(t);
      expect((await layout(t))['1,0'], 'eat');
      expect(await pending(t), ['pizza']);
      expect(find.byKey(const Key('favorites-tray')), findsOneWidget);
      await close(t);
    });

    testWidgets('tap a favorite, then tap a spot', (t) async {
      await open(t, favorites: [pizza, dog]);
      await t.tap(find.byKey(const ValueKey('favorite-22')));
      await t.pump();
      expect(find.text('Tap the spot for “dog”'), findsOneWidget);
      await t.tap(slot(0, 2));
      await settle(t);
      expect((await layout(t))['0,2'], 'dog');
      expect(await pending(t), ['pizza']);
      await close(t);
    });

    testWidgets('"Not now" takes it off the tray; Undo puts it back',
        (t) async {
      await open(t, favorites: [pizza]);
      await t.tap(find.byTooltip('Not now'));
      await settle(t);
      expect(await pending(t), isEmpty);
      expect(find.byKey(const Key('favorites-tray')), findsNothing);
      expect(await layout(t), {'0,0': 'want', '0,1': 'go', '1,0': 'eat'});

      await t.tap(find.text('Undo'));
      await settle(t);
      expect(await pending(t), ['pizza']);
      await close(t);
    });
  });
}
