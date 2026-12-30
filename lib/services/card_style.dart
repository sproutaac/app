// card_style.dart — how a new button looks by default (#48)
//
// Set up the way setup builds boards: a word on one of the starter boards
// gets that board's color and spoken text. Any other word gets its
// Fitzgerald Key color from ARASAAC's word type, in the starter boards'
// shades, with text that's readable on it. Edit Cell fine-tunes from here.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../widgets/symbol/symbol_picker.dart';

class CardStyle {
  const CardStyle({
    required this.backgroundColor,
    required this.textColor,
    this.speakText,
  });

  final String backgroundColor; // '#RRGGBB'
  final String textColor;
  final String? speakText;
}

/// The starter boards' shades of the Fitzgerald Key
class StarterColors {
  static const people = '#FFD54F'; // yellow: people, pronouns
  static const actions = '#7CB342'; // green: verbs
  static const describing = '#AB47BC'; // purple: describing words
  static const things = '#FFA726'; // orange: nouns
  static const social = '#F06292'; // pink: social words
  static const other = '#B0BEC5'; // gray: small and other words
}

class CardStyler {
  CardStyler(this._starter);

  /// Lowercase label → (color, what it says) from the starter boards
  final Map<String, (String, String?)> _starter;

  static const templates = [
    'assets/templates/little_communicator.json',
    'assets/templates/growing_voice.json',
    'assets/templates/big_talker.json',
  ];

  static Future<CardStyler>? _loading;

  /// Loads the starter boards once.
  static Future<CardStyler> load([AssetBundle? bundle]) =>
      _loading ??= _load(bundle ?? rootBundle);

  static Future<CardStyler> _load(AssetBundle bundle) async {
    final starter = <String, (String, String?)>{};
    for (final path in templates) {
      try {
        final json = jsonDecode(await bundle.loadString(path));
        for (final b in (json['buttons'] as List).cast<Map<String, dynamic>>()) {
          final label = (b['label'] as String?)?.trim();
          final hex = rgbToHex(b['background_color'] as String? ?? '');
          if (label == null || label.isEmpty || hex == null) continue;
          final say = b['vocalization'] as String?;
          starter.putIfAbsent(
              label.toLowerCase(), () => (hex, say != label ? say : null));
        }
      } catch (_) {
        // A missing template only loses its exact colors
      }
    }
    return CardStyler(starter);
  }

  static const _peopleHints = [
    'family',
    'pronoun',
    'professional',
    'staff',
    'group',
    'person',
    'people',
  ];

  CardStyle styleFor(SymbolResult symbol) {
    final fromStarter = _starter[symbol.label.trim().toLowerCase()];
    final bg = fromStarter?.$1 ?? _colorFor(symbol);
    return CardStyle(
      backgroundColor: bg,
      textColor: readableTextOn(bg),
      speakText: fromStarter?.$2,
    );
  }

  static String _colorFor(SymbolResult s) {
    final person = s.categories
        .any((c) => _peopleHints.any((h) => c.toLowerCase().contains(h)));
    return switch (s.wordType) {
      1 => StarterColors.people,
      2 when person => StarterColors.people,
      2 => StarterColors.things,
      3 => StarterColors.actions,
      4 => StarterColors.describing,
      5 => StarterColors.social,
      6 => StarterColors.other,
      _ => person ? StarterColors.people : StarterColors.things,
    };
  }

  /// White or near-black, whichever reads better on [hex]
  static String readableTextOn(String hex) {
    final c = Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);
    final l = c.computeLuminance();
    final onWhite = 1.05 / (l + 0.05);
    final onDark = (l + 0.05) / (0.0 + 0.05 + 0.012); // #1C1C1A ≈ 0.012
    return onWhite >= onDark ? '#FFFFFF' : '#1C1C1A';
  }

  static String? rgbToHex(String rgb) {
    final m = RegExp(r'rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)').firstMatch(rgb);
    if (m == null) return null;
    String two(int i) =>
        int.parse(m.group(i)!).clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#${two(1)}${two(2)}${two(3)}'.toUpperCase();
  }
}
