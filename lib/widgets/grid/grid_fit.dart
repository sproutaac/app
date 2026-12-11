import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Size of a [rows]×[columns] grid of square cells that fits inside [box] in
/// BOTH directions, with [spacing] between cells.
///
/// Sizing cells from the width alone made a 4×4 board taller than a landscape
/// screen (iPad in landscape, a wide macOS window), cutting off the bottom
/// rows. Cells keep their row/column positions; only their size changes, so
/// motor planning is unaffected. An unbounded height falls back to the width.
Size fittedGridSize(
  BoxConstraints box, {
  required int rows,
  required int columns,
  required double spacing,
}) {
  final byWidth = (box.maxWidth - spacing * (columns - 1)) / columns;
  final byHeight = box.hasBoundedHeight
      ? (box.maxHeight - spacing * (rows - 1)) / rows
      : byWidth;
  final cell = math.max(0.0, math.min(byWidth, byHeight));
  return Size(
    cell * columns + spacing * (columns - 1),
    cell * rows + spacing * (rows - 1),
  );
}

/// Centers [child] (a square-cell grid) in a box sized by [fittedGridSize].
class FittedGrid extends StatelessWidget {
  final int rows;
  final int columns;
  final double spacing;
  final Widget child;

  const FittedGrid({
    super.key,
    required this.rows,
    required this.columns,
    required this.spacing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size =
            fittedGridSize(box, rows: rows, columns: columns, spacing: spacing);
        return Center(
          child: SizedBox(width: size.width, height: size.height, child: child),
        );
      },
    );
  }
}
