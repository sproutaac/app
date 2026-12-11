import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sprout_aac/widgets/grid/grid_fit.dart';

void main() {
  test('portrait: cells are sized by width', () {
    final size = fittedGridSize(
        const BoxConstraints(maxWidth: 404, maxHeight: 900),
        rows: 4,
        columns: 4,
        spacing: 4);
    expect(size, const Size(404, 404)); // (404 - 12) / 4 = 98 per cell
  });

  test('landscape: cells shrink so every row fits the height', () {
    final size = fittedGridSize(
        const BoxConstraints(maxWidth: 1000, maxHeight: 604),
        rows: 4,
        columns: 4,
        spacing: 4);
    expect(size.height, 604); // (604 - 12) / 4 = 148 per cell
    expect(size.width, 604);
  });

  test('unbounded height falls back to the width', () {
    final size = fittedGridSize(const BoxConstraints(maxWidth: 304),
        rows: 3, columns: 3, spacing: 2);
    expect(size, const Size(304, 304));
  });

  test('tiny space never goes negative', () {
    final size = fittedGridSize(const BoxConstraints(maxWidth: 4, maxHeight: 4),
        rows: 5, columns: 5, spacing: 4);
    expect(size.width, greaterThanOrEqualTo(0));
    expect(size.height, greaterThanOrEqualTo(0));
  });
}
