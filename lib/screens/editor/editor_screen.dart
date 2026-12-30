// ============================================================
// editor_screen.dart — Caregiver board editing mode
//
// Entry: tapping ✏️ in CommunicationScreen.
// PIN gate on entry — first visit sets a PIN, later visits verify.
// Grid mirrors the board layout; each cell (filled or empty)
// opens a CellEditorSheet on tap.
// ============================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../constants/app_theme.dart';
import '../../main.dart';
import '../../models/database.dart';
import '../../models/pending_favorites.dart';
import '../../services/card_style.dart';
import '../../services/contrast.dart';
import '../../services/pin_store.dart';
import '../../widgets/profile/profile_photo.dart';
import '../backup/backup_flow.dart';
import 'cell_editor_sheet.dart';
import '../../widgets/grid/communication_grid.dart' show CellLabel, SymbolImage;
import '../../widgets/grid/grid_fit.dart';
import '../../widgets/symbol/symbol_picker.dart'
    show SymbolPicker, SymbolResult;

class EditorScreen extends ConsumerStatefulWidget {
  final Board board;
  final ChildProfile profile;

  const EditorScreen({super.key, required this.board, required this.profile});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  bool _unlocked = false;

  // This profile's prediction strip setting (#19), kept current for the menu
  late bool _showPredictions = widget.profile.showPredictions;
  late String? _avatarPath = widget.profile.avatarPath;
  // Favorites from setup still to be put on the board (#46)
  late List<SymbolResult> _favorites =
      decodePendingFavorites(widget.profile.pendingFavorites);
  StreamSubscription<ChildProfile?>? _profileSub;
  final _gridKey = GlobalKey<_EditableGridState>();

  @override
  void initState() {
    super.initState();
    // Run after first frame so context is ready for dialogs.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPin());
    _profileSub =
        ref.read(dbProvider).watchProfile(widget.profile.id).listen((p) {
      if (p != null && mounted) {
        setState(() {
          _showPredictions = p.showPredictions;
          _avatarPath = p.avatarPath;
          _favorites = decodePendingFavorites(p.pendingFavorites);
        });
      }
    });
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    super.dispose();
  }

  // The PIN is kept as a salted hash by PinStore (#44): no Keychain prompt
  // on the Mac after an update, and old v0.1.x PINs move over once.
  Future<void> _checkPin() async {
    bool ok;
    final pins = ref.read(pinStoreProvider);
    try {
      final hasPin = await pins.hasPin();
      if (!mounted) return;
      ok = hasPin
          ? await _showVerifyPin(pins, await pins.savedPinHasLetters())
          : await _showSetPin(pins);
    } catch (_) {
      // Secure storage failed. Fail closed (no editing without a PIN), but
      // say why and leave, instead of sitting on a blank screen.
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text("Couldn't save the edit PIN on this device."),
      ));
      ok = false;
    }

    if (ok && mounted) {
      setState(() => _unlocked = true);
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<bool> _showSetPin(PinStore pins) async {
    final pin = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _SetPinDialog(),
    );
    if (pin != null) {
      await pins.setPin(pin);
      return true;
    }
    return false;
  }

  Future<bool> _showVerifyPin(PinStore pins, bool allowLetters) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _VerifyPinDialog(verify: pins.verify, allowLetters: allowLetters),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(dbProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppColors.editModeBanner,
        foregroundColor: AppColors.editModeBannerText,
        iconTheme: const IconThemeData(color: AppColors.editModeBannerText),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.edit_outlined,
                size: 20, color: AppColors.editModeBannerText),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Edit Mode',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: AppColors.editModeBannerText,
                ),
              ),
            ),
          ],
        ),
        actions: [
          // Add a word (#48): the label where there's room, the icon on phones
          if (_unlocked && MediaQuery.sizeOf(context).width >= 600)
            TextButton.icon(
              key: const Key('add-word'),
              icon: const Icon(Icons.add, color: AppColors.editModeBannerText),
              label: const Text(
                'Add a word',
                style: TextStyle(
                    color: AppColors.editModeBannerText,
                    fontWeight: FontWeight.w700),
              ),
              onPressed: () => _gridKey.currentState?.addWord(),
            )
          else if (_unlocked)
            IconButton(
              key: const Key('add-word'),
              tooltip: 'Add a word',
              icon: const Icon(Icons.add, color: AppColors.editModeBannerText),
              onPressed: () => _gridKey.currentState?.addWord(),
            ),
          if (_unlocked)
            PopupMenuButton<String>(
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert,
                  color: AppColors.editModeBannerText),
              onSelected: (choice) async {
                if (choice == 'photo') {
                  final current = await ref
                      .read(dbProvider)
                      .watchProfile(widget.profile.id)
                      .first;
                  if (current != null && context.mounted) {
                    await changeProfilePhoto(context, ref, current);
                  }
                } else if (choice == 'predictions') {
                  await ref
                      .read(dbProvider)
                      .setShowPredictions(widget.profile.id, !_showPredictions);
                } else if (choice == 'backup') {
                  await runBackup(context, ref,
                      origin: backupOriginOf(context));
                } else if (await runRestore(context, ref) && context.mounted) {
                  // This board may be gone now: back to the profiles
                  Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'photo',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The current photo, so it's clear what's set (#43)
                      ProfilePhoto(
                          name: widget.profile.name,
                          path: _avatarPath,
                          radius: 14),
                      const SizedBox(width: 12),
                      Flexible(child: Text('Photo for ${widget.profile.name}')),
                    ],
                  ),
                ),
                CheckedPopupMenuItem(
                  value: 'predictions',
                  checked: _showPredictions,
                  child: Text('Word predictions for ${widget.profile.name}'),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'backup',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.save_alt_outlined),
                      SizedBox(width: 12),
                      Flexible(child: Text('Back up everything')),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'restore',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.restore_outlined),
                      SizedBox(width: 12),
                      Flexible(child: Text('Restore from a backup')),
                    ],
                  ),
                ),
              ],
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Done',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      // The board builds behind the PIN box, so its symbols are loaded by the
      // time the PIN is accepted; it's hidden and not tappable until then
      body: Offstage(
          offstage: !_unlocked,
          child: SafeArea(
            child: Column(
              children: [
                const BackupReminder(),
                Expanded(
                  child: StreamBuilder<List<BoardCell>>(
                    stream: db.watchCellsForBoard(widget.board.id),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return _EditableGrid(
                        key: _gridKey,
                        cells: snapshot.data!,
                        board: widget.board,
                        db: db,
                        profileId: widget.profile.id,
                        favorites: _favorites,
                      );
                    },
                  ),
                ),
              ],
            ),
          )),
    );
  }
}

// ─── Editable Grid ─────────────────────────────────────────────────────────

/// Something being put somewhere on the board: a button being moved (#45)
/// or a favorite from setup (#46).
sealed class _Placing {
  const _Placing();
  String get label;
}

class _MovingCell extends _Placing {
  const _MovingCell(this.cell);
  final BoardCell cell;
  @override
  String get label => cell.label;
}

/// A symbol becoming a button: a favorite from the tray (#46) or a word
/// found with Add a word (#48)
class _PlacingFavorite extends _Placing {
  const _PlacingFavorite(this.symbol, {this.fromTray = true});
  final SymbolResult symbol;
  final bool fromTray;
  @override
  String get label => symbol.label;
}

/// What the Add a word dialog returns
sealed class _AddChoice {
  const _AddChoice();
}

class _AddPicked extends _AddChoice {
  const _AddPicked(this.symbol);
  final SymbolResult symbol;
}

class _AddByHand extends _AddChoice {
  const _AddByHand();
}

/// Add a word (#48): search, pick, and the button is made with the same
/// defaults setup uses. [spot] is true when an empty spot was tapped, which
/// also offers the full form.
Future<_AddChoice?> _askForWord(BuildContext context, {bool spot = false}) =>
    showDialog<_AddChoice>(
      context: context,
      builder: (context) => Dialog(
        key: const Key('add-word-dialog'),
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Add a word',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  spot
                      ? 'Search, then pick a picture. The button is set up '
                          'for you; tap it later to fine-tune.'
                      : 'Search, pick a picture, then tap the spot for it. '
                          'The button is set up for you; tap it later to '
                          'fine-tune.',
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                SymbolPicker(
                  autofocus: true,
                  onSelected: (s) => Navigator.pop(context, _AddPicked(s)),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (spot)
                      Flexible(
                        child: TextButton(
                          onPressed: () =>
                              Navigator.pop(context, const _AddByHand()),
                          child: const Text('Set it up by hand'),
                        ),
                      ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );


/// Drag on touch screens starts with a press and hold, so a tap still opens
/// the button; with a mouse, dragging starts as soon as it moves.
bool get _dragWithLongPress =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

class _EditableGrid extends StatefulWidget {
  final List<BoardCell> cells;
  final Board board;
  final AppDatabase db;
  final int profileId;
  final List<SymbolResult> favorites;

  const _EditableGrid({
    super.key,
    required this.cells,
    required this.board,
    required this.db,
    required this.profileId,
    this.favorites = const [],
  });

  @override
  State<_EditableGrid> createState() => _EditableGridState();
}

class _EditableGridState extends State<_EditableGrid> {
  /// Set while choosing a spot by tapping (the way that needs no dragging)
  _Placing? _placing;

  BoardCell? _cellAt(int row, int col) {
    for (final c in widget.cells) {
      if (c.rowIndex == row && c.colIndex == col) return c;
    }
    return null;
  }

  void _say(String message, {Future<void> Function()? undo}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text(message),
      // With an action, Flutter keeps a SnackBar up until it's dismissed;
      // this one goes after a few seconds
      persist: false,
      duration: const Duration(seconds: 5),
      action: undo == null
          ? null
          : SnackBarAction(label: 'Undo', onPressed: () => undo()),
    ));
  }

  Future<void> _place(_Placing item, int row, int col) async {
    setState(() => _placing = null);
    final db = widget.db;
    final there = _cellAt(row, col);
    switch (item) {
      case _MovingCell(:final cell):
        if (cell.rowIndex == row && cell.colIndex == col) return;
        final fromRow = cell.rowIndex, fromCol = cell.colIndex;
        await db.placeCell(cell.id, row, col);
        _say(
          there == null
              ? 'Moved “${cell.label}”'
              : 'Swapped “${cell.label}” and “${there.label}”',
          undo: () => db.placeCell(cell.id, fromRow, fromCol),
        );
      case _PlacingFavorite(:final symbol, :final fromTray):
        if (there != null && !await _confirmReplace(there, symbol)) return;
        final before = widget.favorites;
        final style = (await CardStyler.load()).styleFor(symbol);
        final id = await db.placeSymbol(widget.board.id, row, col,
            label: symbol.label,
            symbolId: symbol.id,
            symbolUrl: symbol.imageUrl,
            backgroundColor: style.backgroundColor,
            textColor: style.textColor,
            speakText: style.speakText);
        if (fromTray) {
          await db.setPendingFavorites(
              widget.profileId,
              encodePendingFavorites(
                  [for (final f in before) if (f.id != symbol.id) f]));
        }
        _say(
          there == null
              ? 'Added “${symbol.label}” to the board'
              : 'Replaced “${there.label}” with “${symbol.label}”',
          undo: () async {
            if (there == null) {
              await db.deleteCell(id);
            } else {
              await db.upsertCell(there.toCompanion(true));
            }
            if (fromTray) {
              await db.setPendingFavorites(
                  widget.profileId, encodePendingFavorites(before));
            }
          },
        );
    }
  }

  /// Add a word from Edit Mode's bar: search, then tap the spot
  Future<void> addWord() async {
    final choice = await _askForWord(context);
    if (choice is _AddPicked && mounted) {
      setState(
          () => _placing = _PlacingFavorite(choice.symbol, fromTray: false));
    }
  }

  /// An empty spot tapped: search, and the button goes right there
  Future<void> _addAt(int row, int col, VoidCallback byHand) async {
    final choice = await _askForWord(context, spot: true);
    if (!mounted) return;
    switch (choice) {
      case _AddPicked(:final symbol):
        await _place(_PlacingFavorite(symbol, fromTray: false), row, col);
      case _AddByHand():
        byHand();
      case null:
        break;
    }
  }

  Future<bool> _confirmReplace(BoardCell there, SymbolResult symbol) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Replace “${there.label}” with “${symbol.label}”?'),
        content: Text(
            'The new button takes this spot. “${there.label}” comes off '
            'the board.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _dismiss(SymbolResult symbol) async {
    final before = widget.favorites;
    await widget.db.setPendingFavorites(
        widget.profileId,
        encodePendingFavorites([
          for (final f in before)
            if (f.id != symbol.id) f
        ]));
    if (_placing case _PlacingFavorite(symbol: final s) when s == symbol) {
      setState(() => _placing = null);
    }
    _say('Removed “${symbol.label}” from favorites to add',
        undo: () => widget.db.setPendingFavorites(
            widget.profileId, encodePendingFavorites(before)));
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    final placing = _placing;

    // On short screens the tray takes the hint's place, so the buttons stay
    // big enough to hit
    final short = MediaQuery.sizeOf(context).height < 700;
    final showHint = placing != null || widget.favorites.isEmpty || !short;

    return Column(
      children: [
        // Hint banner, or what to do while choosing a spot
        if (showHint)
          Container(
            width: double.infinity,
            color: AppColors.editModeBanner,
            padding: EdgeInsets.symmetric(
                vertical: placing == null ? 8 : 2, horizontal: 16),
            child: placing == null
                ? const Text(
                    'Tap to edit · Drag to move or swap',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.editModeBannerText,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Text(
                          placing is _MovingCell
                              ? 'Tap where “${placing.label}” should go'
                              : 'Tap the spot for “${placing.label}”',
                          key: const Key('placing-banner'),
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.editModeBannerText,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _placing = null),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
          ),
        if (widget.favorites.isNotEmpty)
          _FavoritesTray(
            favorites: widget.favorites,
            selected: placing is _PlacingFavorite ? placing.symbol : null,
            onTap: (s) => setState(() => _placing = _PlacingFavorite(s)),
            onDismiss: _dismiss,
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FittedGrid(
              rows: board.gridRows,
              columns: board.gridColumns,
              spacing: 4,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: board.gridColumns,
                  childAspectRatio: 1.0,
                  crossAxisSpacing: 4,
                  mainAxisSpacing: 4,
                ),
                itemCount: board.gridRows * board.gridColumns,
                itemBuilder: (context, index) {
                  final row = index ~/ board.gridColumns;
                  final col = index % board.gridColumns;
                  final cell = _cellAt(row, col);
                  return DragTarget<_Placing>(
                    onWillAcceptWithDetails: (d) => switch (d.data) {
                      _MovingCell(cell: final c) => c.id != cell?.id,
                      _PlacingFavorite() => true,
                    },
                    onAcceptWithDetails: (d) => _place(d.data, row, col),
                    builder: (context, candidates, _) => _EditableCell(
                      key: ValueKey('slot-${row}_$col'),
                      cell: cell,
                      row: row,
                      col: col,
                      board: board,
                      db: widget.db,
                      highlighted: candidates.isNotEmpty ||
                          (placing != null &&
                              !(placing is _MovingCell &&
                                  placing.cell.id == cell?.id)),
                      onTap: placing == null
                          ? null
                          : () => _place(placing, row, col),
                      onAddHere: (byHand) => _addAt(row, col, byHand),
                      onStartMove: (c) =>
                          setState(() => _placing = _MovingCell(c)),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Favorites tray (#46) ───────────────────────────────────────────────────

class _FavoritesTray extends StatelessWidget {
  final List<SymbolResult> favorites;
  final SymbolResult? selected;
  final void Function(SymbolResult) onTap;
  final void Function(SymbolResult) onDismiss;

  const _FavoritesTray({
    required this.favorites,
    required this.selected,
    required this.onTap,
    required this.onDismiss,
  });

  Widget _draggable(SymbolResult s) {
    final data = _PlacingFavorite(s);
    final feedback = _FavoriteFeedback(symbol: s);
    final ghost = Opacity(opacity: 0.4, child: _chip(s));
    return _dragWithLongPress
        ? LongPressDraggable<_Placing>(
            data: data,
            feedback: feedback,
            childWhenDragging: ghost,
            child: _chip(s))
        : Draggable<_Placing>(
            data: data,
            feedback: feedback,
            childWhenDragging: ghost,
            child: _chip(s));
  }

  // One row, so the board keeps its size on phones; scrolls sideways if
  // the names don't fit
  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('favorites-tray'),
      height: 48,
      color: AppColors.surface,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          const Center(
            child: Tooltip(
              message: 'Favorites picked in setup: drag one onto the board, '
                  'or tap it and then tap a spot',
              child: Text(
                'Add favorites:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          for (final s in favorites)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Center(child: _draggable(s)),
            ),
        ],
      ),
    );
  }

  Widget _chip(SymbolResult s) => Semantics(
        hint: 'Put “${s.label}” on the board: drag it, or tap it and then '
            'tap a spot',
        child: _bareChip(s),
      );

  Widget _bareChip(SymbolResult s) => InputChip(
        key: ValueKey('favorite-${s.id}'),
        visualDensity: VisualDensity.compact,
        avatar: _FavoriteImage(url: s.imageUrl, size: 24),
        label: Text(s.label),
        selected: identical(s, selected) || s.id == selected?.id,
        onPressed: () => onTap(s),
        onDeleted: () => onDismiss(s),
        deleteButtonTooltipMessage: 'Not now',
        // No tooltip: on touch screens it would take the press-and-hold
        // that starts a drag
      );
}

class _FavoriteImage extends StatelessWidget {
  final String url;
  final double size;
  const _FavoriteImage({required this.url, required this.size});

  // Same as the symbol search in setup, where these were picked
  @override
  Widget build(BuildContext context) => Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.image_outlined, size: size, color: Colors.black38),
      );
}

class _FavoriteFeedback extends StatelessWidget {
  final SymbolResult symbol;
  const _FavoriteFeedback({required this.symbol});

  @override
  Widget build(BuildContext context) => Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FavoriteImage(url: symbol.imageUrl, size: 64),
              const SizedBox(height: 4),
              Text(symbol.label,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );
}

// ─── Editable Cell ──────────────────────────────────────────────────────────

class _EditableCell extends StatelessWidget {
  final BoardCell? cell;
  final int row;
  final int col;
  final Board board;
  final AppDatabase db;

  /// Outlined as a place to drop, or to tap while choosing a spot
  final bool highlighted;

  /// Replaces opening the editor while choosing a spot
  final VoidCallback? onTap;

  /// "Move or swap" in the editor: choose the new spot by tapping
  final void Function(BoardCell cell)? onStartMove;

  /// An empty spot tapped: Add a word there; its argument opens the full
  /// form instead
  final void Function(VoidCallback byHand)? onAddHere;

  const _EditableCell({
    super.key,
    required this.cell,
    required this.row,
    required this.col,
    required this.board,
    required this.db,
    this.highlighted = false,
    this.onTap,
    this.onStartMove,
    this.onAddHere,
  });

  Color _parseColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return AppColors.green;
    }
  }

  void _openEditor(BuildContext context) {
    final c = cell;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CellEditorSheet(
        cell: c,
        row: row,
        col: col,
        boardId: board.id,
        db: db,
        onMove: c == null || onStartMove == null ? null : () => onStartMove!(c),
      ),
    );
  }

  Widget _outlined(Widget child) => !highlighted
      ? child
      : Stack(fit: StackFit.expand, children: [
          child,
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.primary, width: 3),
              ),
            ),
          ),
        ]);

  @override
  Widget build(BuildContext context) {
    final tap = onTap ?? () => _openEditor(context);
    if (cell == null) {
      return GestureDetector(
        onTap: onTap ??
            (onAddHere == null
                ? tap
                : () => onAddHere!(() => _openEditor(context))),
        child: _outlined(Container(
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Colors.grey.shade300,
              width: 1.5,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
          ),
          child: const Center(
            child: Icon(Icons.add_rounded, color: Colors.black26, size: 32),
          ),
        )),
      );
    }

    final body = GestureDetector(onTap: tap, child: _outlined(_body()));
    return LayoutBuilder(builder: (context, box) {
      final feedback = Material(
        color: Colors.transparent,
        elevation: 8,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
            width: box.maxWidth, height: box.maxHeight, child: _body()),
      );
      final ghost = Opacity(opacity: 0.3, child: _body());
      final data = _MovingCell(cell!);
      return Semantics(
        hint: 'Drag to move or swap',
        child: _dragWithLongPress
            ? LongPressDraggable<_Placing>(
                data: data,
                feedback: feedback,
                childWhenDragging: ghost,
                child: body,
              )
            : Draggable<_Placing>(
                data: data,
                feedback: feedback,
                childWhenDragging: ghost,
                child: body,
              ),
      );
    });
  }

  Widget _body() {
    final bgColor = _parseColor(cell!.backgroundColor);
    // Readable on its color, whatever was stored (#51)
    final textColor = readableTextColorOn(cell!.backgroundColor);
    return Stack(
      // The cell fills its square, like on the board (it was a thin strip)
      fit: StackFit.expand,
      children: [
        // Cell body
        Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Colors.white,
              width: 2,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  // Same picture as the board (own photo or saved symbol)
                  child: (cell!.customImagePath != null ||
                          (cell!.symbolUrl?.isNotEmpty ?? false))
                      ? SymbolImage(cell: cell!)
                      : Icon(
                          Icons.image_outlined,
                          color: textColor.withValues(alpha: 0.4),
                          size: 28,
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: CellLabel(cell: cell!, color: textColor),
              ),
            ],
          ),
        ),
        // Edit badge
        Positioned(
          top: 4,
          right: 4,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.edit, size: 12, color: Colors.black54),
          ),
        ),
      ],
    );
  }
}

// ─── PIN Dialogs ────────────────────────────────────────────────────────────

/// PIN boxes take digits only, typed or pasted (#42). Saving already
/// required 4 digits, so every stored PIN is numeric.
final _pinFormatters = [FilteringTextInputFormatter.digitsOnly];

class _SetPinDialog extends StatefulWidget {
  const _SetPinDialog();

  @override
  State<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends State<_SetPinDialog> {
  final _pin1 = TextEditingController();
  final _pin2 = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin1.dispose();
    _pin2.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pin1.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      setState(() => _error = 'PIN must be exactly 4 digits');
      return;
    }
    if (pin != _pin2.text.trim()) {
      setState(() => _error = "PINs don't match");
      return;
    }
    Navigator.pop(context, pin);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set Edit Mode PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Choose a 4-digit PIN so children can\'t accidentally edit the board.',
            style: TextStyle(fontSize: 14, color: Colors.black54),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _pin1,
            keyboardType: TextInputType.number,
            inputFormatters: _pinFormatters,
            maxLength: 4,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'PIN',
              counterText: '',
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pin2,
            keyboardType: TextInputType.number,
            inputFormatters: _pinFormatters,
            maxLength: 4,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Confirm PIN',
              counterText: '',
            ),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                style: const TextStyle(color: Colors.red, fontSize: 13)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Set PIN'),
        ),
      ],
    );
  }
}

class _VerifyPinDialog extends StatefulWidget {
  final Future<bool> Function(String pin) verify;

  /// A PIN set in v0.1.x may have letters (#42); it still has to unlock
  final bool allowLetters;

  const _VerifyPinDialog({required this.verify, this.allowLetters = false});

  @override
  State<_VerifyPinDialog> createState() => _VerifyPinDialogState();
}

class _VerifyPinDialogState extends State<_VerifyPinDialog> {
  final _controller = TextEditingController();
  bool _wrong = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await widget.verify(_controller.text.trim());
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      _controller.clear();
      setState(() => _wrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Mode PIN'),
      content: TextField(
        controller: _controller,
        keyboardType: widget.allowLetters
            ? TextInputType.visiblePassword
            : TextInputType.number,
        inputFormatters: widget.allowLetters ? null : _pinFormatters,
        maxLength: 4,
        obscureText: true,
        autofocus: true,
        decoration: InputDecoration(
          labelText: 'Enter PIN',
          counterText: '',
          errorText: _wrong ? 'Incorrect PIN' : null,
        ),
        onChanged: (_) => setState(() => _wrong = false),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}
