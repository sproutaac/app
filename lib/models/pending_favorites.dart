// pending_favorites.dart — favorites picked in setup that aren't on the
// board yet (#46). Stored on the profile as a JSON list; Edit Mode shows
// them in a tray to drag onto the board.

import 'dart:convert';

import '../widgets/symbol/symbol_picker.dart';

String? encodePendingFavorites(List<SymbolResult> favorites) =>
    favorites.isEmpty
        ? null
        : jsonEncode([
            for (final f in favorites)
              {'id': f.id, 'label': f.label, 'imageUrl': f.imageUrl},
          ]);

List<SymbolResult> decodePendingFavorites(String? json) {
  if (json == null || json.isEmpty) return const [];
  try {
    return [
      for (final m in (jsonDecode(json) as List).cast<Map<String, dynamic>>())
        if (m['id'] is String &&
            m['label'] is String &&
            m['imageUrl'] is String)
          SymbolResult(
              id: m['id'] as String,
              label: m['label'] as String,
              imageUrl: m['imageUrl'] as String),
    ];
  } catch (_) {
    return const []; // unreadable: show no tray rather than fail
  }
}
