import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Boards with their own "I" button shouldn't also say "I" on verb buttons:
  // tapping I + want used to speak "I I want".
  for (final file in Directory('assets/templates')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))) {
    test('${file.uri.pathSegments.last}: no doubled "I"', () {
      final board = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final buttons = (board['buttons'] as List).cast<Map<String, dynamic>>();
      final hasI = buttons.any((b) => b['label'] == 'I');
      if (!hasI) return;
      final doubled = buttons
          .where((b) =>
              b['label'] != 'I' &&
              (b['vocalization'] as String? ?? '').startsWith('I '))
          .map((b) => b['label']);
      expect(doubled, isEmpty);
    });
  }
}
