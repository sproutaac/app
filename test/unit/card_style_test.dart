// card_style_test.dart — a new button's default look (#48): the starter
// boards' color for their words, otherwise the Fitzgerald Key color for
// ARASAAC's word type, with readable text.

import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/services/card_style.dart';
import 'package:sprout_aac/widgets/symbol/symbol_picker.dart';

SymbolResult word(String label, int? type, [List<String> cats = const []]) =>
    SymbolResult(
        id: label,
        label: label,
        imageUrl: '',
        wordType: type,
        categories: cats);

void main() {
  late CardStyler styler;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    styler = await CardStyler.load();
  });

  test('a word on a starter board gets that board\'s color', () {
    // Whatever ARASAAC says, the starter boards win
    expect(styler.styleFor(word('want', 2)).backgroundColor, '#7CB342');
    expect(styler.styleFor(word('Stop', null)).backgroundColor, '#E53935');
    expect(styler.styleFor(word('yes', 5)).backgroundColor, '#1E88E5');
    expect(styler.styleFor(word('I', 1)).backgroundColor, '#FFD54F');
  });

  test('other words get the Fitzgerald Key color for their type', () {
    String bg(SymbolResult s) => styler.styleFor(s).backgroundColor;
    expect(bg(word('Taylor', 1)), StarterColors.people);
    expect(bg(word('grandma', 2, ['elderly', 'family'])), StarterColors.people);
    expect(bg(word('teacher', 2, ['educational staff'])), StarterColors.people);
    expect(bg(word('dog', 2, ['mammal', 'pet'])), StarterColors.things);
    expect(bg(word('pizza', 2, ['traditional dish'])), StarterColors.things);
    expect(bg(word('run', 3)), StarterColors.actions);
    expect(bg(word('happy', 4)), StarterColors.describing);
    expect(bg(word('hello', 5)), StarterColors.social);
    expect(bg(word('the', 6)), StarterColors.other);
    expect(bg(word('mystery', null)), StarterColors.things,
        reason: 'no type (an old cached symbol): treated as a thing');
  });

  test('text is whichever of white or dark reads better', () {
    expect(CardStyler.readableTextOn(StarterColors.people), '#1C1C1A');
    expect(CardStyler.readableTextOn(StarterColors.other), '#1C1C1A');
    expect(CardStyler.readableTextOn('#E53935'), '#FFFFFF');
    expect(CardStyler.readableTextOn('#1E88E5'), '#1C1C1A'); // 4.6:1 vs 3.7:1
    expect(CardStyler.readableTextOn('#AB47BC'), '#FFFFFF');
  });

  test('rgb() from the board files', () {
    expect(CardStyler.rgbToHex('rgb(124, 179, 66)'), '#7CB342');
    expect(CardStyler.rgbToHex('nope'), isNull);
  });
}
