import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // UI uses line icons, never emoji (they render differently on every
  // platform and screen readers announce them oddly). Comments are fine.
  test('no emoji in app code outside comments', () {
    final emoji =
        RegExp('[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true);
    final hits = <String>[];
    for (final f
        in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        if (emoji.hasMatch(line)) hits.add('${f.path}:${i + 1}');
      }
    }
    expect(hits, isEmpty);
  });
}
