// orientation.dart: which way the screen may turn (#16)
//
// Phones stay upright: turned sideways, a 4×4 or 5×5 board would shrink to
// 33–57 pt buttons, under the 60 pt minimum, and the board would change
// size every time the phone turned. Tablets (and the Mac) turn freely;
// their buttons stay over 100 pt either way.

import 'package:flutter/services.dart';

/// Shortest side, in logical points, below which a screen counts as a phone
/// (Material's compact/medium breakpoint).
const double phoneShortestSide = 600;

bool isPhone(Size logicalSize) => logicalSize.shortestSide < phoneShortestSide;

/// Orientations for a screen of [logicalSize]; empty means all of them.
List<DeviceOrientation> allowedOrientations(Size logicalSize) =>
    isPhone(logicalSize)
        ? const [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]
        : const [];
