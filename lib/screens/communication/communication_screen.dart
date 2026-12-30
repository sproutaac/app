// ============================================================
// communication_screen.dart — Child-facing AAC board view
//
// Design principles:
//   • Full screen — no distracting chrome in communication mode
//   • Sentence bar always visible at top for built-up phrases
//   • Edit mode button small and unobtrusive (caregiver only)
//   • Grid fills available space — cells sized by constraints
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../constants/app_theme.dart';
import '../../main.dart';
import '../../models/database.dart';
import '../../services/tts_service.dart';
import '../../widgets/grid/communication_grid.dart';
import '../editor/editor_screen.dart';
import '../../widgets/profile/profile_photo.dart';

class CommunicationScreen extends ConsumerStatefulWidget {
  final ChildProfile profile;

  const CommunicationScreen({super.key, required this.profile});

  @override
  ConsumerState<CommunicationScreen> createState() =>
      _CommunicationScreenState();
}

class _CommunicationScreenState extends ConsumerState<CommunicationScreen> {
  final List<String> _words = [];
  Board? _homeBoard;
  bool _loading = true;
  // The last word said (its label): what predictions follow, and the first
  // half of the next word pair the model learns.
  String? _lastLabel;

  // The prediction strip (#19): a per-profile setting from Edit Mode,
  // followed live so it changes as soon as the caregiver comes back.
  late bool _showPredictions = widget.profile.showPredictions;
  StreamSubscription<ChildProfile?>? _profileSub;

  // The board's cells, so a suggested word speaks like its button would
  List<BoardCell> _cells = const [];

  @override
  void initState() {
    super.initState();
    _loadBoard();
    _initTts();
    _profileSub =
        ref.read(dbProvider).watchProfile(widget.profile.id).listen((p) {
      if (p != null && p.showPredictions != _showPredictions && mounted) {
        setState(() => _showPredictions = p.showPredictions);
      }
    });
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    super.dispose();
  }

  /// Teaches the model that [word] followed the previous word.
  void _learn(String word) {
    final prev = _lastLabel;
    if (prev != null) {
      ref
          .read(dbProvider)
          .updatePredictionWeight(widget.profile.id, prev, word);
    }
  }

  Future<void> _loadBoard() async {
    final db = ref.read(dbProvider);
    final board = await db.getHomeBoardForChild(widget.profile.id);
    if (mounted) {
      setState(() {
        _homeBoard = board;
        _loading = false;
      });
    }
  }

  Future<void> _initTts() async {
    await ref.read(ttsServiceProvider).initialize(
          rate: widget.profile.voiceRate,
          pitch: widget.profile.voicePitch,
          volume: widget.profile.voiceVolume,
          voiceIdentifier: widget.profile.voiceIdentifier,
        );
  }

  void _onCellTapped(BoardCell cell) {
    setState(() {
      switch (cell.actionType) {
        case 'speak':
          _learn(cell.label);
          _words.add(cell.speakText ?? cell.label);
          _lastLabel = cell.label;
        case 'backspace':
          if (_words.isNotEmpty) _words.removeLast();
        // Keep _lastLabel so predictions stay relevant.
        case 'clear':
          _words.clear();
          _lastLabel = null;
      }
    });
  }

  Future<void> _onPredictionTapped(String word) async {
    // Say it the way its button would ("want" can say "I want")
    final cell = _cells
        .where((c) => c.label == word && c.actionType == 'speak')
        .firstOrNull;
    final spoken = cell?.speakText ?? word;
    _learn(word);
    setState(() {
      _words.add(spoken);
      _lastLabel = word;
    });
    final db = ref.read(dbProvider);
    if (cell != null) {
      await db.recordTap(widget.profile.id, cell.id, cell.label);
    }
    await ref.read(ttsServiceProvider).speak(spoken);
  }

  Future<void> _speakAll() async {
    if (_words.isEmpty) return;
    await ref.read(ttsServiceProvider).speak(_words.join(' '));
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(dbProvider);

    return Scaffold(
      // Cream, like the home screen; the buttons stay the brightest thing
      backgroundColor: AppColors.surface,
      // The white bar runs up under the status bar
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // The bar (and predictions) on white, edged in this child's
            // color from the home screen, so it's clear whose board it is
            Container(
              padding:
                  EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(
                      color: profileColorFor(widget.profile.id), width: 3),
                ),
              ),
              child: Column(children: [
                _SentenceBar(
                  words: _words,
                  onBack: () => Navigator.pop(context),
                  onSpeakAll: _speakAll,
                  onBackspace: () {
                    if (_words.isNotEmpty) {
                      setState(() => _words.removeLast());
                    }
                  },
                  onClear: () => setState(() => _words.clear()),
                  onEditMode: () {
                    if (_homeBoard != null) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => EditorScreen(
                            board: _homeBoard!,
                            profile: widget.profile,
                          ),
                        ),
                      );
                    }
                  },
                ),
                // Always the same height while on, with or without words, so
                // the grid never moves (motor planning)
                if (_showPredictions)
                  Container(
                    key: const Key('prediction-strip'),
                    height: _PredictionStrip.height,
                    color: Colors.white,
                    child: _lastLabel == null
                        ? null
                        : _PredictionStrip(
                            key: ValueKey('${_lastLabel}_${_words.length}'),
                            lastLabel: _lastLabel!,
                            childId: widget.profile.id,
                            db: db,
                            onTap: _onPredictionTapped,
                          ),
                  ),
              ]),
            ),
            // The bar took the status bar's space; the grid mustn't add it
            // again as padding
            Expanded(
              child: MediaQuery.removePadding(
                  context: context, removeTop: true, child: _buildGrid(db)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid(AppDatabase db) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_homeBoard == null) {
      return _NoBoard(name: widget.profile.name, hasBoard: false);
    }

    return StreamBuilder<List<BoardCell>>(
      stream: db.watchCellsForBoard(_homeBoard!.id),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final cells = snapshot.data!;
        _cells = cells;
        if (cells.isEmpty) {
          return _NoBoard(name: widget.profile.name, hasBoard: true);
        }

        return Padding(
          padding: const EdgeInsets.all(8),
          child: CommunicationGrid(
            cells: cells,
            gridColumns: _homeBoard!.gridColumns,
            gridRows: _homeBoard!.gridRows,
            childId: widget.profile.id,
            db: db,
            accessMethod: widget.profile.accessMethod,
            scanSpeedMs: widget.profile.scanSpeedMs,
            onCellTapped: _onCellTapped,
          ),
        );
      },
    );
  }
}

// ─── Prediction Strip ─────────────────────────────────────────────────────────
// Shown below the sentence bar when a word has been spoken.
// Keyed on lastLabel so it re-fetches whenever the preceding word changes.

class _PredictionStrip extends StatefulWidget {
  static const double height = 60;

  final String lastLabel;
  final int childId;
  final AppDatabase db;
  final Future<void> Function(String word) onTap;

  const _PredictionStrip({
    super.key,
    required this.lastLabel,
    required this.childId,
    required this.db,
    required this.onTap,
  });

  @override
  State<_PredictionStrip> createState() => _PredictionStripState();
}

class _PredictionStripState extends State<_PredictionStrip> {
  late Future<List<String>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.db.getPredictions(widget.childId, widget.lastLabel);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<String>>(
      future: _future,
      builder: (context, snapshot) {
        final predictions = snapshot.data ?? [];
        if (predictions.isEmpty) return const SizedBox.shrink();

        // Large, well-spaced targets: children with motor differences use this
        return ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: predictions.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final word = predictions[i];
            return Semantics(
              button: true,
              label: 'Suggested word: $word',
              excludeSemantics: true,
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: const BorderSide(color: AppColors.green, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => widget.onTap(word),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 72),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          word,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ─── Sentence Bar ─────────────────────────────────────────────────────────────

class _SentenceBar extends StatelessWidget {
  final List<String> words;
  final VoidCallback onBack;
  final Future<void> Function() onSpeakAll;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onEditMode;

  const _SentenceBar({
    required this.words,
    required this.onBack,
    required this.onSpeakAll,
    required this.onBackspace,
    required this.onClear,
    required this.onEditMode,
  });

  @override
  Widget build(BuildContext context) {
    final hasWords = words.isNotEmpty;

    return SizedBox(
      height: 64,
      child: Row(
        children: [
          // Home / back button
          IconButton(
            icon: const Icon(Icons.home_outlined),
            color: AppColors.primary,
            tooltip: 'Back to profiles',
            onPressed: onBack,
          ),

          // Sentence display — scrollable, tappable to speak
          Expanded(
            child: GestureDetector(
              onTap: hasWords ? onSpeakAll : null,
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.surfaceVariant),
                ),
                child: hasWords
                    ? ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: words.length,
                        separatorBuilder: (_, __) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: VerticalDivider(
                            width: 12,
                            color: Colors.grey.shade300,
                          ),
                        ),
                        itemBuilder: (_, i) => Center(
                          child: Text(
                            words[i],
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppColors.onSurface,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          'Tap symbols to build a sentence',
                          style: TextStyle(
                            color: Colors.grey.shade400,
                            fontSize: 13,
                          ),
                        ),
                      ),
              ),
            ),
          ),

          // Speak all — only visible when words present
          if (hasWords)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: IconButton.filled(
                icon: const Icon(Icons.volume_up_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                tooltip: 'Speak sentence',
                onPressed: onSpeakAll,
              ),
            ),

          // Backspace — only visible when words present
          if (hasWords)
            IconButton(
              icon: const Icon(Icons.backspace_outlined),
              color: Colors.grey.shade600,
              tooltip: 'Remove last word',
              onPressed: onBackspace,
            ),

          // Edit mode toggle (caregiver only)
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            color: Colors.grey.shade400,
            tooltip: 'Edit mode (caregiver)',
            onPressed: onEditMode,
          ),
        ],
      ),
    );
  }
}

// ─── No Board Placeholder ─────────────────────────────────────────────────────

class _NoBoard extends StatelessWidget {
  final String name;
  final bool hasBoard; // true = board exists but is empty

  const _NoBoard({required this.name, required this.hasBoard});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.grid_off_outlined,
              size: 72,
              color: Colors.grey.shade300,
            ),
            const SizedBox(height: 24),
            Text(
              hasBoard
                  ? "$name's board has no symbols yet"
                  : 'No board set up yet',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Tap the pencil button above to add symbols.',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey.shade500,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
