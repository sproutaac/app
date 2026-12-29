import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/services/orientation.dart';

void main() {
  test('phones stay upright, either way up', () {
    for (final size in const [Size(360, 640), Size(393, 852), Size(440, 956)]) {
      expect(allowedOrientations(size),
          [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
      // Measured the same whichever way the phone is held at launch
      expect(allowedOrientations(size.flipped), allowedOrientations(size));
    }
  });

  test('tablets and desktop windows turn freely', () {
    for (final size in const [Size(744, 1133), Size(800, 1280), Size(1376, 1032)]) {
      expect(allowedOrientations(size), isEmpty);
      expect(isPhone(size), isFalse);
    }
  });

  test('600 pt shortest side is the phone/tablet line', () {
    expect(isPhone(const Size(599, 900)), isTrue);
    expect(isPhone(const Size(600, 900)), isFalse);
  });
}
