// ============================================================
// cell_editor_sheet.dart — Modal bottom sheet for editing a cell
//
// Handles both new cells (cell == null) and existing cells.
// Fields: label, symbol picker, background color, action type,
//         optional speak-text override.
// ============================================================

import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../constants/app_theme.dart';
import '../../models/database.dart';
import '../../services/card_style.dart';
import '../../widgets/symbol/symbol_picker.dart';

class CellEditorSheet extends StatefulWidget {
  final BoardCell? cell; // null = new cell
  final int row;
  final int col;
  final int boardId;
  final AppDatabase db;

  /// "Move or swap": closes the editor and lets the caregiver tap where the
  /// button should go (#45). Only for buttons already on the board.
  final VoidCallback? onMove;

  const CellEditorSheet({
    super.key,
    required this.cell,
    required this.row,
    required this.col,
    required this.boardId,
    required this.db,
    this.onMove,
  });

  @override
  State<CellEditorSheet> createState() => _CellEditorSheetState();
}

class _CellEditorSheetState extends State<CellEditorSheet> {
  late final TextEditingController _labelController;
  late final TextEditingController _speakController;
  late Color _bgColor;
  late String _actionType;
  String? _symbolId;
  String? _symbolUrl;
  String? _customImagePath;
  bool _saving = false;

  /// The symbol search is open (from the start for a new button)
  late bool _searching = widget.cell == null;

  /// The word was typed here, so picking a picture leaves it alone
  bool _labelTyped = false;

  /// A color was chosen here, so picking a picture leaves it alone
  bool _colorPicked = false;

  /// A new picture brings the word's usual color, as Add a word does (#48)
  Future<void> _followColor(SymbolResult symbol) async {
    if (_colorPicked) return;
    final style = (await CardStyler.load()).styleFor(symbol);
    if (!mounted || _colorPicked || _symbolId != symbol.id) return;
    setState(() => _bgColor = _parseColor(style.backgroundColor));
  }

  bool get _hasPicture =>
      _customImagePath != null || (_symbolUrl?.isNotEmpty ?? false);

  Widget _picture() {
    const broken = Icon(Icons.image_not_supported_outlined, color: Colors.grey);
    if (_customImagePath != null) {
      return Image.file(File(_customImagePath!),
          fit: BoxFit.contain, errorBuilder: (_, __, ___) => broken);
    }
    if (_symbolUrl?.isNotEmpty ?? false) {
      return Image.network(_symbolUrl!,
          fit: BoxFit.contain, errorBuilder: (_, __, ___) => broken);
    }
    return const Icon(Icons.image_outlined, color: Colors.black26, size: 36);
  }

  @override
  void initState() {
    super.initState();
    final c = widget.cell;
    _labelController = TextEditingController(text: c?.label ?? '');
    _speakController = TextEditingController(text: c?.speakText ?? '');
    _bgColor = c != null ? _parseColor(c.backgroundColor) : AppColors.primary;
    _actionType = c?.actionType ?? 'speak';
    _symbolId = c?.symbolId;
    _symbolUrl = c?.symbolUrl;
    _customImagePath = c?.customImagePath;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _speakController.dispose();
    super.dispose();
  }

  Color _parseColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return AppColors.primary;
    }
  }

  // Extracts RGB as '#RRGGBB'.
  String _colorToHex(Color c) {
    // Color.r/g/b are 0–1; rounding them as they were saved near-black (#49)
    String two(double v) =>
        (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final r = two(c.r);
    final g = two(c.g);
    final b = two(c.b);
    return '#$r$g$b'.toUpperCase();
  }

  // Pick white or black text based on background luminance.
  // White or near-black, whichever reads better (same rule as Add a word)
  String get _textColorHex => CardStyler.readableTextOn(_colorToHex(_bgColor));

  Future<void> _save() async {
    final label = _labelController.text.trim();
    if (label.isEmpty) return;

    setState(() => _saving = true);

    await widget.db.upsertCell(BoardCellsCompanion(
      id: widget.cell != null ? Value(widget.cell!.id) : const Value.absent(),
      boardId: Value(widget.boardId),
      rowIndex: Value(widget.row),
      colIndex: Value(widget.col),
      label: Value(label),
      symbolId: Value(_symbolId),
      symbolUrl: Value(_symbolUrl),
      customImagePath: Value(_customImagePath),
      backgroundColor: Value(_colorToHex(_bgColor)),
      textColor: Value(_textColorHex),
      actionType: Value(_actionType),
      speakText: _speakController.text.trim().isNotEmpty
          ? Value(_speakController.text.trim())
          : const Value(null),
      updatedAt: Value(DateTime.now()),
    ));

    if (!mounted) return;
    // Confirm it, like every change in Edit Mode
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(content: Text('Saved “$label”')));
  }

  Future<void> _delete() async {
    if (widget.cell == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete cell?'),
        content: Text('Remove "${widget.cell!.label}" from the board?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await widget.db.deleteCell(widget.cell!.id);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.cell == null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Handle ───────────────────────────────────────────────────────
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Title + delete ────────────────────────────────────────────────
            Row(
              children: [
                Text(
                  isNew ? 'New Cell' : 'Edit Cell',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (!isNew)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: 'Delete cell',
                    onPressed: _delete,
                  ),
              ],
            ),
            // Its own row: beside the title it didn't fit on phones
            if (!isNew && widget.onMove != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.open_with),
                  label: const Text('Move or swap'),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onMove!();
                  },
                ),
              ),
            ],
            const SizedBox(height: 20),

            // ── Picture ───────────────────────────────────────────────────────
            // First, and big: changing a button's picture is the main edit
            const _SectionLabel('Picture'),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  key: const Key('current-picture'),
                  width: 88,
                  height: 88,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _picture(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FilledButton.icon(
                        icon:
                            Icon(_searching ? Icons.expand_less : Icons.search),
                        label: Text(_searching
                            ? 'Close search'
                            : (_hasPicture
                                ? 'Change picture'
                                : 'Find a picture')),
                        onPressed: () =>
                            setState(() => _searching = !_searching),
                      ),
                      if (_hasPicture)
                        TextButton(
                          style: TextButton.styleFrom(
                              foregroundColor: Colors.grey.shade700),
                          onPressed: () => setState(() {
                            _symbolId = null;
                            _symbolUrl = null;
                            _customImagePath = null;
                          }),
                          child: const Text('Remove picture'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (_searching) ...[
              const SizedBox(height: 12),
              SymbolPicker(
                selectedIds: _symbolId != null ? {_symbolId!} : {},
                onSelected: (symbol) => setState(() {
                  _symbolId = symbol.id;
                  _symbolUrl = symbol.imageUrl;
                  _customImagePath = null; // the photo would still show
                  _searching = false;
                  // The word follows the new picture unless it was typed
                  // here; it can still be changed below
                  if (!_labelTyped || _labelController.text.trim().isEmpty) {
                    _labelController.text = symbol.label;
                  }
                  _followColor(symbol);
                }),
              ),
            ],
            const SizedBox(height: 20),

            // ── Label ─────────────────────────────────────────────────────────
            const _SectionLabel('Label'),
            const SizedBox(height: 8),
            TextField(
              key: const Key('label-field'),
              // Scroll the whole box above the keyboard, not just the cursor
              scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 56),
              controller: _labelController,
              onChanged: (_) => _labelTyped = true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                hintText: 'e.g. "more", "dog", "help"',
              ),
            ),
            const SizedBox(height: 20),

            // ── Background color ─────────────────────────────────────────────
            const _SectionLabel('Color'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: FitzgeraldColors.presets.map((color) {
                final selected = _bgColor.toARGB32() == color.toARGB32();
                return GestureDetector(
                  onTap: () => setState(() {
                    _bgColor = color;
                    _colorPicked = true;
                  }),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color:
                            selected ? AppColors.primary : Colors.grey.shade300,
                        width: selected ? 3 : 1,
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.4),
                                blurRadius: 6,
                              )
                            ]
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // ── Action ────────────────────────────────────────────────────────
            const _SectionLabel('Action'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _actionType,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'speak', child: Text('Speak label')),
                DropdownMenuItem(value: 'navigate', child: Text('Go to board')),
                DropdownMenuItem(value: 'back', child: Text('Go back')),
                DropdownMenuItem(value: 'clear', child: Text('Clear sentence')),
                DropdownMenuItem(
                    value: 'backspace', child: Text('Remove last word')),
              ],
              onChanged: (v) => setState(() => _actionType = v ?? 'speak'),
            ),

            // Speak text override — only relevant for 'speak' action
            if (_actionType == 'speak') ...[
              const SizedBox(height: 16),
              const _SectionLabel('Speak text (optional)'),
              const SizedBox(height: 4),
              Text(
                'Override what gets spoken. Leave blank to use the label.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _speakController,
                decoration: InputDecoration(
                  hintText: _labelController.text.trim().isNotEmpty
                      ? _labelController.text.trim()
                      : 'Same as label',
                ),
              ),
            ],
            const SizedBox(height: 28),

            // ── Save ──────────────────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  textStyle: const TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(isNew ? 'Add Cell' : 'Save Changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: Colors.black54,
      ),
    );
  }
}
