// readable_text_test.dart — every button's text is readable on its color
// (#51), whatever text color was stored.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/services/contrast.dart';
import 'package:sprout_aac/services/tts_service.dart';
import 'package:sprout_aac/widgets/grid/communication_grid.dart';

import '../helpers/test_helpers.dart';

BoardCell cell(String label, String bg, String stored) => BoardCell(
    id: label.hashCode,
    boardId: 1,
    rowIndex: 0,
    colIndex: 0,
    label: label,
    backgroundColor: bg,
    textColor: stored,
    fontSize: 16,
    actionType: 'speak',
    isVisible: true,
    updatedAt: DateTime(2026));

void main() {
  test('white or dark, whichever has more contrast', () {
    expect(readableTextOn('#7CB342'), darkText); // green: 6.8 vs 2.5
    expect(readableTextOn('#FFA726'), darkText); // orange: 8.8 vs 1.9
    expect(readableTextOn('#FFD54F'), darkText); // yellow
    expect(readableTextOn('#E53935'), '#FFFFFF'); // red: 4.2 vs 4.0
    expect(readableTextOn('#AB47BC'), '#FFFFFF'); // purple
    expect(readableTextOn('#000000'), '#FFFFFF');
    expect(readableTextOn('nonsense'), '#FFFFFF');
  });

  for (final (bg, expected) in [
    ('#7CB342', const Color(0xFF1C1C1A)),
    ('#E53935', const Color(0xFFFFFFFF)),
  ]) {
    testWidgets('the board draws readable text on $bg, ignoring stored white',
        (tester) async {
      final tts = MockTtsService();
      stubTtsService(tts);
      final db = makeTestDb();
      addTearDown(db.close);
      await tester.pumpWidget(ProviderScope(
        overrides: [ttsServiceProvider.overrideWithValue(tts)],
        child: MaterialApp(
          home: Scaffold(
            body: CommunicationGrid(
              cells: [cell('word', bg, '#FFFFFF')],
              gridColumns: 1,
              gridRows: 1,
              childId: 1,
              db: db,
            ),
          ),
        ),
      ));
      final text = tester.widget<Text>(find.text('word'));
      expect(text.style?.color, expected);
    });
  }
}
