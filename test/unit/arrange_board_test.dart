// arrange_board_test.dart — moving and swapping buttons (#45), putting
// favorites from setup on the board (#46), and how they're stored.

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/models/pending_favorites.dart';
import 'package:sprout_aac/onboarding/onboarding_provider.dart';
import 'package:sprout_aac/widgets/symbol/symbol_picker.dart';

import '../helpers/test_helpers.dart';

void main() {
  late AppDatabase db;
  late int boardId;

  Future<int> cell(int r, int c, String label,
          {String color = '#4A90D9', String? photo, String? speak}) =>
      db.upsertCell(BoardCellsCompanion.insert(
        boardId: boardId,
        rowIndex: r,
        colIndex: c,
        label: label,
        backgroundColor: Value(color),
        customImagePath: Value(photo),
        speakText: Value(speak),
      ));

  Future<Map<String, String>> layout() async => {
        for (final c in await db.getCellsForBoard(boardId))
          '${c.rowIndex},${c.colIndex}': c.label,
      };

  setUp(() async {
    db = makeTestDb();
    final pid =
        await db.insertProfile(ChildProfilesCompanion.insert(name: 'Alex'));
    boardId = await db.insertBoard(BoardsCompanion.insert(
        childId: pid, name: 'Home', isHomeBoard: const Value(true)));
  });
  tearDown(() => db.close());

  group('placeCell', () {
    test('onto another button swaps the two, nothing else moves', () async {
      final want = await cell(0, 0, 'want');
      await cell(0, 1, 'go');
      await cell(1, 0, 'eat');
      await db.placeCell(want, 0, 1);
      expect(await layout(), {'0,0': 'go', '0,1': 'want', '1,0': 'eat'});
    });

    test('onto an empty spot moves it', () async {
      final want = await cell(0, 0, 'want');
      await cell(0, 1, 'go');
      await db.placeCell(want, 2, 2);
      expect(await layout(), {'0,1': 'go', '2,2': 'want'});
    });

    test('onto its own spot changes nothing', () async {
      final want = await cell(0, 0, 'want');
      await db.placeCell(want, 0, 0);
      expect(await layout(), {'0,0': 'want'});
    });

    test('swapping back undoes a swap', () async {
      final want = await cell(0, 0, 'want');
      await cell(0, 1, 'go');
      await db.placeCell(want, 0, 1);
      await db.placeCell(want, 0, 0);
      expect(await layout(), {'0,0': 'want', '0,1': 'go'});
    });

    test("a button keeps everything but its spot", () async {
      final want = await cell(0, 0, 'want', color: '#E74C3C', speak: 'I want');
      await db.placeCell(want, 1, 1);
      final moved = (await db.getCellsForBoard(boardId)).single;
      expect((moved.id, moved.backgroundColor, moved.speakText),
          (want, '#E74C3C', 'I want'));
    });
  });

  group('placeSymbol', () {
    test('onto a button replaces it in the same spot, with the new look', () async {
      final eat = await cell(1, 1, 'eat',
          color: '#F5A623', photo: '/x/eat.jpg', speak: 'I am hungry');
      final id = await db.placeSymbol(boardId, 1, 1,
          label: 'pizza', symbolId: '123', symbolUrl: 'https://x/123.png',
          backgroundColor: '#FFA726',
          textColor: '#1C1C1A');
      expect(id, eat);
      final c = (await db.getCellsForBoard(boardId)).single;
      expect(c.label, 'pizza');
      expect(c.symbolId, '123');
      expect(c.symbolUrl, 'https://x/123.png');
      expect(c.backgroundColor, '#FFA726', reason: "the new word's color");
      expect(c.textColor, '#1C1C1A');
      expect(c.customImagePath, isNull, reason: 'the old photo would show');
      expect(c.speakText, isNull, reason: 'it would say the old word');
      expect(c.actionType, 'speak');
    });

    test('onto an empty spot makes a new button', () async {
      await cell(0, 0, 'want');
      await db.placeSymbol(boardId, 2, 0,
          label: 'grandma', symbolId: '9', symbolUrl: 'https://x/9.png',
          backgroundColor: '#FFD54F',
          textColor: '#1C1C1A');
      expect(await layout(), {'0,0': 'want', '2,0': 'grandma'});
    });
  });

  group('pending favorites', () {
    const pizza =
        SymbolResult(id: '1', label: 'pizza', imageUrl: 'https://x/1.png');
    const dog =
        SymbolResult(id: '2', label: 'dog', imageUrl: 'https://x/2.png');

    test('round trip, in order', () {
      final back = decodePendingFavorites(encodePendingFavorites([pizza, dog]));
      expect([for (final s in back) (s.id, s.label, s.imageUrl)],
          [('1', 'pizza', 'https://x/1.png'), ('2', 'dog', 'https://x/2.png')]);
    });

    test('none is stored as null', () {
      expect(encodePendingFavorites(const []), isNull);
      expect(decodePendingFavorites(null), isEmpty);
    });

    test('damaged JSON shows no tray instead of failing', () {
      expect(decodePendingFavorites('not json'), isEmpty);
      expect(decodePendingFavorites('[{"id": 1}]'), isEmpty);
    });

    test('onboarding keeps what is needed to place each favorite', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final n = container.read(onboardingProvider.notifier);
      n.addFavoriteSymbol('1', symbol: pizza);
      n.addFavoriteSymbol('2', symbol: dog);
      n.removeFavoriteSymbol('1');
      expect(container.read(onboardingProvider).favorites.map((s) => s.label),
          ['dog']);
    });
  });
}
