// Layout audit (#16): every screen at real device sizes (phones upright,
// tablets both ways). Fails on anything clipped, a board cell under 60 pt,
// or the cell editor's label field hidden by the keyboard. Prints a report
// of every screen and cell size at the end.

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/onboarding/onboarding.dart';
import 'package:sprout_aac/screens/communication/communication_screen.dart';
import 'package:sprout_aac/screens/editor/cell_editor_sheet.dart';
import 'package:sprout_aac/screens/editor/editor_screen.dart';
import 'package:sprout_aac/screens/home/profile_selection_screen.dart';

import '../helpers/test_helpers.dart';

class Device {
  final String name;
  final Size size; // portrait, logical points
  final EdgeInsets safe; // portrait safe area
  const Device(this.name, this.size, this.safe);
}

const devices = [
  Device('Android small 360x640', Size(360, 640), EdgeInsets.only(top: 24)),
  Device('iPhone SE 375x667', Size(375, 667), EdgeInsets.only(top: 20)),
  Device('iPhone 16 393x852', Size(393, 852),
      EdgeInsets.only(top: 59, bottom: 34)),
  Device(
      'Pixel 8 412x915', Size(412, 915), EdgeInsets.only(top: 40, bottom: 24)),
  Device('iPhone Pro Max 440x956', Size(440, 956),
      EdgeInsets.only(top: 62, bottom: 34)),
  Device('iPad mini 744x1133', Size(744, 1133),
      EdgeInsets.only(top: 24, bottom: 20)),
  Device('Android tab 800x1280', Size(800, 1280),
      EdgeInsets.only(top: 24, bottom: 24)),
  Device('iPad 11in 834x1194', Size(834, 1194),
      EdgeInsets.only(top: 24, bottom: 20)),
  Device('iPad Pro 13 1032x1376', Size(1032, 1376),
      EdgeInsets.only(top: 24, bottom: 20)),
];

final report = <String>[];
final problems = <String>[];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDownAll(() {
    // ignore: avoid_print
    print('\n===== LAYOUT REPORT =====\n${report.join('\n')}');
  });

  for (final d in devices) {
    // Phones are locked upright (lib/services/orientation.dart)
    for (final landscape
        in d.size.shortestSide < 600 ? [false] : [false, true]) {
      final size = landscape ? d.size.flipped : d.size;
      final safe = landscape
          ? EdgeInsets.only(
              left: d.safe.top > 30 ? d.safe.top : 0,
              right: d.safe.top > 30 ? d.safe.top : 0,
              top: d.safe.top > 30 ? 0 : d.safe.top,
              bottom: d.safe.bottom > 0 ? 21 : 0)
          : d.safe;
      final tag = '${d.name} ${landscape ? 'landscape' : 'portrait'}';

      Future<void> setView(WidgetTester t, {double keyboard = 0}) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        t.view.padding = FakeViewPadding(
            left: safe.left,
            top: safe.top,
            right: safe.right,
            bottom: safe.bottom);
        t.view.viewPadding = t.view.padding;
        t.view.viewInsets = FakeViewPadding(bottom: keyboard);
        addTearDown(t.view.reset);
      }

      List<String> errors = [];
      void capture() {
        errors = [];
        FlutterError.onError = (e) {
          final where = RegExp(r'lib/[\w/]+\.dart:\d+')
              .firstMatch(e.toString())
              ?.group(0);
          errors.add('${e.exceptionAsString().split('\n').first} @ $where');
        };
      }

      void note(String screen, [String extra = '']) {
        final o = errors.where((e) => e.contains('overflow')).toSet();
        final other = errors.where((e) => !e.contains('overflow')).toSet();
        final bits = [
          if (o.isNotEmpty) 'OVERFLOW ${o.join('; ')}',
          if (other.isNotEmpty) 'ERR ${other.join('; ')}',
          if (extra.isNotEmpty) extra,
        ];
        final line =
            '$tag | $screen | ${bits.isEmpty ? 'ok' : bits.join(' | ')}';
        report.add(line);
        if (o.isNotEmpty ||
            other.isNotEmpty ||
            extra.contains(RegExp('BELOW|HIDDEN'))) {
          problems.add(line);
        }
      }

      testWidgets('$tag: profiles + board + editor', (t) async {
        final original = FlutterError.onError;
        await setView(t);
        final db = makeTestDb();
        final tts = MockTtsService();
        final sym = MockSymbolService();
        stubTtsService(tts);
        stubSymbolService(sym);
        mockSecureStorage(storedPin: '1234');
        final profiles = <ChildProfile>[];
        final boards = <Board>[];
        await t.runAsync(() async {
          for (final n in [3, 4, 5]) {
            final pid = await db.insertProfile(ChildProfilesCompanion.insert(
                name: 'Alexandria $n',
                gridColumns: Value(n),
                gridRows: Value(n),
                showPredictions: const Value(true)));
            final bid = await db.insertBoard(BoardsCompanion.insert(
                childId: pid,
                name: 'Home',
                isHomeBoard: const Value(true),
                gridColumns: Value(n),
                gridRows: Value(n)));
            for (var r = 0; r < n; r++) {
              for (var c = 0; c < n; c++) {
                await db.upsertCell(BoardCellsCompanion.insert(
                    boardId: bid, rowIndex: r, colIndex: c, label: 'word$r$c'));
              }
            }
            await db.updatePredictionWeight(pid, 'word00', 'please');
            await db.updatePredictionWeight(pid, 'word00', 'more');
            await db.updatePredictionWeight(pid, 'word00', 'help me');
          }
          profiles.addAll(await db.getAllProfiles());
          boards.addAll(await db.select(db.boards).get());
        });
        Widget app(Widget home) => ProviderScope(
            overrides: allOverrides(db: db, symbols: sym, tts: tts),
            child: MaterialApp(home: home));
        Future<void> settle() async {
          for (var i = 0; i < 4; i++) {
            await t.runAsync(
                () => Future.delayed(const Duration(milliseconds: 10)));
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        capture();
        await t.pumpWidget(app(const ProfileSelectionScreen()));
        await settle();
        note('profiles');

        for (var i = 0; i < 3; i++) {
          capture();
          await t.pumpWidget(app(CommunicationScreen(profile: profiles[i])));
          await settle();
          await t.tap(find.text('word00').first);
          await settle();
          // sentence with several words
          for (var k = 0; k < 6; k++) {
            await t.tap(find.text('word01').last);
            await t.pump();
          }
          await settle();
          final grid = t.getSize(find.byType(GridView));
          final n = profiles[i].gridColumns;
          final cell = (grid.width - 8 * (n - 1)) / n;
          note('board ${n}x$n',
              'cell ${cell.toStringAsFixed(0)}pt${cell < 59.5 ? ' BELOW 60' : ''}');
        }

        capture();
        await t.pumpWidget(
            app(EditorScreen(board: boards[2], profile: profiles[2])));
        await t.pump(const Duration(milliseconds: 400));
        await t.enterText(find.byType(TextField), '1234');
        await t.tap(find.text('Unlock'));
        await settle();
        final g = t.getSize(find.byType(GridView));
        final ec = (g.width - 16) / 5;
        note('editor 5x5',
            'cell ${ec.toStringAsFixed(0)}pt${ec < 59.5 ? ' BELOW 60' : ''}');

        // With the favorites tray from setup showing (#46)
        await t.runAsync(() => db.setPendingFavorites(
            profiles[2].id,
            '[{"id":"1","label":"grandma","imageUrl":"https://x/1.png"},'
            '{"id":"2","label":"strawberries","imageUrl":"https://x/2.png"},'
            '{"id":"3","label":"trampoline","imageUrl":"https://x/3.png"}]'));
        await settle();
        expect(find.byKey(const Key('favorites-tray')), findsOneWidget);
        final gt = t.getSize(find.byType(GridView));
        final et = (gt.width - 16) / 5;
        note('editor 5x5 + favorites',
            'cell ${et.toStringAsFixed(0)}pt${et < 59.5 ? ' BELOW 60' : ''}');

        await t.pumpWidget(const SizedBox());
        await t.pump(Duration.zero);
        await t.runAsync(db.close);
        FlutterError.onError = original;
        expect(problems.where((p) => p.startsWith(tag)), isEmpty);
      });

      for (final kb in [0.0, landscape ? 200.0 : 300.0]) {
        testWidgets('$tag: cell editor sheet kb=$kb', (t) async {
          final original = FlutterError.onError;
          await setView(t);
          final db = makeTestDb();
          final sym = MockSymbolService();
          stubSymbolService(sym);
          capture();
          await t.pumpWidget(ProviderScope(
            overrides:
                allOverrides(db: db, symbols: sym, tts: MockTtsService()),
            child: MaterialApp(
              home: Builder(builder: (context) {
                return Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        // An existing button: the header has Move or swap
                        // and Delete next to the title
                        builder: (_) => CellEditorSheet(
                            cell: BoardCell(
                                id: 1,
                                boardId: 1,
                                rowIndex: 0,
                                colIndex: 0,
                                label: 'bathroom',
                                backgroundColor: '#4A90D9',
                                textColor: '#FFFFFF',
                                fontSize: 16,
                                actionType: 'speak',
                                isVisible: true,
                                updatedAt: DateTime(2026)),
                            row: 0,
                            col: 0,
                            boardId: 1,
                            db: db,
                            onMove: () {}),
                      ),
                      child: const Text('open'),
                    ),
                  ),
                );
              }),
            ),
          ));
          await t.tap(find.text('open'));
          await t.pumpAndSettle();
          // As on a device: tap the label field, then the keyboard comes up.
          // Is the field scrolled into view above it?
          final field = find.byKey(const Key('label-field'));
          await t.tap(field);
          await t.pump();
          t.view.viewInsets = FakeViewPadding(bottom: kb);
          await t.pumpAndSettle();
          final r = t.getRect(field);
          final visibleBottom = size.height - kb;
          note(
              'cell editor kb=${kb.toInt()}',
              r.bottom > visibleBottom
                  ? 'LABEL FIELD HIDDEN (bottom ${r.bottom.toInt()} > ${visibleBottom.toInt()})'
                  : '');
          await t.runAsync(db.close);
          FlutterError.onError = original;
          expect(problems.where((p) => p.startsWith(tag)), isEmpty);
        });
      }

      testWidgets('$tag: onboarding', (t) async {
        final original = FlutterError.onError;
        await setView(t);
        final sym = MockSymbolService();
        stubSymbolService(sym);
        final db = makeTestDb();
        Widget app(Widget c) => ProviderScope(
            overrides:
                allOverrides(db: db, symbols: sym, tts: MockTtsService()),
            child: MaterialApp(home: Scaffold(body: c)));
        final steps = <String, Widget>{
          'welcome': StepWelcome(onNext: () {}),
          'profile': StepProfile(onNext: () {}, onBack: () {}),
          'template': StepTemplate(onNext: () {}, onBack: () {}),
          'personalize': StepPersonalize(onNext: () {}, onBack: () {}),
          'pin': StepPin(onNext: () {}, onBack: () {}),
          'done': const StepDone(),
        };
        for (final e in steps.entries) {
          capture();
          await t.pumpWidget(app(e.value));
          await t.pump(const Duration(milliseconds: 300));
          note('onboarding ${e.key}');
        }
        await t.pumpWidget(const SizedBox());
        await t.runAsync(db.close);
        FlutterError.onError = original;
        expect(problems.where((p) => p.startsWith(tag)), isEmpty);
      });
    }
  }
}
