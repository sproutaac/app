// ============================================================
// communication_grid.dart — The core child-facing UI
//
// Design principles:
//   • Large, high-contrast tap targets (minimum 60x60dp)
//   • No editing affordances visible in communication mode
//   • Motor planning: cells never move
//   • Switch scanning scaffolding (off until switch input lands in #21)
//   • Immediate audio feedback on every tap
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../constants/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/database.dart';
import '../../services/contrast.dart';
import '../../services/tts_service.dart';
import 'grid_fit.dart';

class CommunicationGrid extends ConsumerStatefulWidget {
  final List<BoardCell> cells;
  final int gridColumns;
  final int gridRows;
  final int childId;
  final String accessMethod; // 'touch' | 'switch_single' | 'switch_dual'
  final int scanSpeedMs;

  /// Whether a switch profile scans. Off until switches can select (#21):
  /// a moving highlight nothing can select only confuses (#55). Tests turn
  /// it on to check the scan order.
  final bool scanningEnabled;
  final AppDatabase db;
  final void Function(BoardCell cell)? onNavigate;
  final void Function(BoardCell cell)? onCellTapped;

  const CommunicationGrid({
    super.key,
    required this.cells,
    required this.gridColumns,
    required this.gridRows,
    required this.childId,
    required this.db,
    this.accessMethod = 'touch',
    this.scanSpeedMs = 1500,
    this.scanningEnabled = false,
    this.onNavigate,
    this.onCellTapped,
  });

  @override
  ConsumerState<CommunicationGrid> createState() => _CommunicationGridState();
}

class _CommunicationGridState extends ConsumerState<CommunicationGrid> {
  // For switch scanning
  int _scanIndex = 0;
  bool _isScanning = false;
  Timer? _scanTimer;

  bool get _scans => widget.scanningEnabled && widget.accessMethod != 'touch';

  /// What the scan steps through: only buttons the child can see, in
  /// reading order (hidden ones used to get an invisible turn, #21)
  List<BoardCell> get _scanOrder => widget.cells
      .where((c) => c.isVisible)
      .toList()
    ..sort((a, b) => a.rowIndex != b.rowIndex
        ? a.rowIndex.compareTo(b.rowIndex)
        : a.colIndex.compareTo(b.colIndex));

  @override
  void initState() {
    super.initState();
    if (_scans) {
      _startScanning();
    }
  }

  void _startScanning() {
    _isScanning = true;
    _advanceScan();
  }

  void _advanceScan() {
    if (!_isScanning || !mounted) return;
    _scanTimer?.cancel();
    _scanTimer = Timer(Duration(milliseconds: widget.scanSpeedMs), () {
      if (!mounted || !_isScanning) return;
      final count = _scanOrder.length;
      // Nothing to scan (no visible buttons): wait, don't divide by zero (#55)
      if (count > 0) {
        setState(() => _scanIndex = (_scanIndex + 1) % count);
      }
      _advanceScan();
    });
  }

  Future<void> _handleCellTap(BoardCell cell) async {
    final tts = ref.read(ttsServiceProvider);

    // Record usage for prediction model
    await widget.db.recordTap(
      widget.childId,
      cell.id,
      cell.label,
    );

    // The word-pair model is trained by CommunicationScreen, which also sees
    // taps on the prediction strip and only counts spoken words (#19)

    if (!mounted) return;

    // Handle action type
    switch (cell.actionType) {
      case 'speak':
        final textToSpeak = cell.speakText ?? cell.label;
        if (textToSpeak.isNotEmpty) {
          await tts.speak(textToSpeak);
        }
        widget.onCellTapped?.call(cell);

      case 'navigate':
        widget.onNavigate?.call(cell);

      case 'back':
        if (Navigator.canPop(context)) Navigator.pop(context);

      case 'clear':
        widget.onCellTapped?.call(cell);

      case 'backspace':
        widget.onCellTapped?.call(cell);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Build a complete grid with empty cells for unfilled positions
    final Map<String, BoardCell> cellMap = {
      for (final c in widget.cells) '${c.rowIndex}_${c.colIndex}': c
    };

    return FittedGrid(
      rows: widget.gridRows,
      columns: widget.gridColumns,
      spacing: 4,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: widget.gridColumns,
          childAspectRatio: 1.0,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
        ),
        itemCount: widget.gridRows * widget.gridColumns,
        itemBuilder: (context, index) {
          final row = index ~/ widget.gridColumns;
          final col = index % widget.gridColumns;
          final cell = cellMap['${row}_$col'];

          if (cell == null || !cell.isVisible) {
            return const SizedBox.shrink();
          }

          final order = _scanOrder;
          final isScanned = _scans &&
              order.isNotEmpty &&
              order[_scanIndex % order.length].id == cell.id;

          return _CommunicationCell(
            cell: cell,
            isScanned: isScanned,
            onTap: () => _handleCellTap(cell),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _isScanning = false;
    _scanTimer?.cancel();
    super.dispose();
  }
}

class _CommunicationCell extends StatefulWidget {
  final BoardCell cell;
  final bool isScanned;
  final VoidCallback onTap;

  const _CommunicationCell({
    required this.cell,
    required this.isScanned,
    required this.onTap,
  });

  @override
  State<_CommunicationCell> createState() => _CommunicationCellState();
}

class _CommunicationCellState extends State<_CommunicationCell>
    with SingleTickerProviderStateMixin {
  late AnimationController _pressController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 80),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeIn),
    );
  }

  Color _parseColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return AppColors.green;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _parseColor(widget.cell.backgroundColor);
    // Readable on its color, whatever was stored (#51)
    final textColor = readableTextColorOn(widget.cell.backgroundColor);

    return ScaleTransition(
      scale: _scaleAnimation,
      child: GestureDetector(
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) {
          _pressController.reverse();
          widget.onTap();
        },
        onTapCancel: () => _pressController.reverse(),
        child: Semantics(
          label: widget.cell.label,
          button: true,
          selected: widget.isScanned,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              border: widget.isScanned
                  ? Border.all(color: Colors.yellow, width: 4)
                  : Border.all(color: bgColor.withValues(alpha: 0.3), width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Symbol image
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                    child: SymbolImage(cell: widget.cell),
                  ),
                ),
                // Label
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                  child: CellLabel(cell: widget.cell, color: textColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }
}

/// A cell's picture: its own photo, else its symbol (kept on the device
/// after the first download), else a placeholder. Shared with Edit Mode so
/// both screens show the same thing and reuse the same saved symbols.
class SymbolImage extends StatelessWidget {
  final BoardCell cell;

  const SymbolImage({super.key, required this.cell});

  @override
  Widget build(BuildContext context) {
    // Priority: custom local photo > cached remote > placeholder
    if (cell.customImagePath != null) {
      final file = File(cell.customImagePath!);
      return Image.file(
        file,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }

    if (cell.symbolUrl != null && cell.symbolUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: cell.symbolUrl!,
        fit: BoxFit.contain,
        // Show saved symbols at once instead of fading each one in
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholderFadeInDuration: Duration.zero,
        errorWidget: (_, __, ___) => _placeholder(),
        placeholder: (_, __) => _placeholder(),
      );
    }

    return _placeholder();
  }

  Widget _placeholder() {
    // A square, whatever the cell's size (#16)
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Icon(
            Icons.image_outlined,
            color: Colors.white54,
            size: 32,
          ),
        ),
      ),
    );
  }
}

/// A cell's label. A single word shrinks to fit on one line rather than
/// breaking mid-word ("bathroo/m" on small phones); phrases wrap to two
/// lines (#16). Shared by the board and Edit Mode.
class CellLabel extends StatelessWidget {
  final BoardCell cell;
  final Color color;

  const CellLabel({super.key, required this.cell, required this.color});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: color,
      fontSize: cell.fontSize.toDouble(),
      fontWeight: FontWeight.w600,
      height: 1.1,
    );
    if (!cell.label.trim().contains(RegExp(r'\s'))) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(cell.label,
            style: style, textAlign: TextAlign.center, maxLines: 1),
      );
    }
    return Text(
      cell.label,
      style: style,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
