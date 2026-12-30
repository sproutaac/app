// contrast.dart — readable text on any button color (#51)
//
// Every button's text is white or near-black, whichever has more contrast
// with its color. Worked out when the button is drawn, so boards made
// before this (white text everywhere) read well too.

import 'dart:ui';

const darkText = '#1C1C1A';
const _darkLuminance = 0.0116; // #1C1C1A

/// '#FFFFFF' or [darkText], whichever reads better on [hex] ('#RRGGBB').
/// White if [hex] can't be read.
String readableTextOn(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  if (value == null) return '#FFFFFF';
  final l = Color(value | 0xFF000000).computeLuminance();
  final onWhite = 1.05 / (l + 0.05);
  final onDark = (l + 0.05) / (_darkLuminance + 0.05);
  return onWhite >= onDark ? '#FFFFFF' : darkText;
}

/// White or near-black, whichever reads better on [color]
Color readableOn(Color color) {
  final l = color.computeLuminance();
  return 1.05 / (l + 0.05) >= (l + 0.05) / (_darkLuminance + 0.05)
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF1C1C1A);
}

/// The same, as a [Color], for drawing
Color readableTextColorOn(String hex) =>
    readableTextOn(hex) == '#FFFFFF'
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF1C1C1A);
