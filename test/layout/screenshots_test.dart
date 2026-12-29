// Screenshots of every screen at real device sizes (#16), with the app's
// real fonts. Only runs when SCREENSHOTS_DIR is set:
//   SCREENSHOTS_DIR=/some/dir flutter test test/layout/screenshots_test.dart
// Symbols come from the internet, so cells show their placeholder here.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/constants/app_theme.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/onboarding/onboarding.dart';
import 'package:sprout_aac/screens/communication/communication_screen.dart';
import 'package:sprout_aac/screens/editor/editor_screen.dart';
import 'package:sprout_aac/screens/home/profile_selection_screen.dart';

import '../helpers/test_helpers.dart';

final outDir = Platform.environment['SCREENSHOTS_DIR'];

class Device {
  final String slug;
  final Size size;
  final EdgeInsets safe;
  final bool landscape;
  const Device(this.slug, this.size, this.safe, {this.landscape = false});
}

const devices = [
  Device('phone-small-360', Size(360, 640), EdgeInsets.only(top: 24)),
  Device('iphone-se', Size(375, 667), EdgeInsets.only(top: 20)),
  Device('iphone-16', Size(393, 852), EdgeInsets.only(top: 59, bottom: 34)),
  Device('ipad-mini', Size(744, 1133), EdgeInsets.only(top: 24, bottom: 20)),
  Device(
      'ipad-mini-land', Size(1133, 744), EdgeInsets.only(top: 24, bottom: 20),
      landscape: true),
  Device('ipad-pro-13', Size(1032, 1376), EdgeInsets.only(top: 24, bottom: 20)),
  Device('ipad-pro-13-land', Size(1376, 1032),
      EdgeInsets.only(top: 24, bottom: 20),
      landscape: true),
];

Future<void> loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(rootBundle.load(f));
    }
    await loader.load();
  }

  await family('DMSans', [
    'assets/fonts/DMSans-Regular.ttf',
    'assets/fonts/DMSans-Medium.ttf',
    'assets/fonts/DMSans-SemiBold.ttf',
    'assets/fonts/DMSans-Bold.ttf',
  ]);
  await family(
      'Lora', ['assets/fonts/Lora-SemiBold.ttf', 'assets/fonts/Lora-Bold.ttf']);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/development';
  final icons = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  final roboto = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
  final mi = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
  await mi.load();
  final rb = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.sublistView(roboto.readAsBytesSync())));
  await rb.load();
}

void main() {
  if (outDir == null) {
    test('screenshots (set SCREENSHOTS_DIR to run)', () {}, skip: true);
    return;
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
    Directory(outDir!).createSync(recursive: true);
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final d in devices) {
    testWidgets('screenshots ${d.slug}', (t) async {
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = d.size * 2;
      t.view.padding =
          FakeViewPadding(top: d.safe.top * 2, bottom: d.safe.bottom * 2);
      t.view.viewPadding = t.view.padding;
      addTearDown(t.view.reset);

      final key = GlobalKey();
      Future<void> shot(String name) async {
        await t.pump(const Duration(milliseconds: 400));
        await t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$outDir/${d.slug}--$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      final db = makeTestDb();
      final tts = MockTtsService();
      final sym = MockSymbolService();
      stubTtsService(tts);
      stubSymbolService(sym);
      mockSecureStorage(storedPin: '1234');
      const words = [
        'I',
        'want',
        'more',
        'help',
        'stop',
        'go',
        'eat',
        'drink',
        'play',
        'yes',
        'no',
        'all done',
        'like',
        'feel',
        'look',
        'bathroom',
      ];
      const colors = [
        '#F59E0B',
        '#16A34A',
        '#16A34A',
        '#2563EB',
        '#DC2626',
        '#16A34A',
        '#16A34A',
        '#16A34A',
        '#16A34A',
        '#7C3AED',
        '#7C3AED',
        '#DC2626',
        '#16A34A',
        '#16A34A',
        '#16A34A',
        '#2563EB'
      ];
      late List<ChildProfile> profiles;
      late Board board;
      await t.runAsync(() async {
        for (final name in ['Maya', 'Jordan', 'Sam']) {
          await db.insertProfile(ChildProfilesCompanion.insert(
              name: name,
              gridColumns: const Value(4),
              gridRows: const Value(4),
              showPredictions: const Value(true)));
        }
        profiles = await db.getAllProfiles();
        final bid = await db.insertBoard(BoardsCompanion.insert(
            childId: profiles.first.id,
            name: 'Home',
            isHomeBoard: const Value(true),
            gridColumns: const Value(4),
            gridRows: const Value(4)));
        for (var i = 0; i < 16; i++) {
          await db.upsertCell(BoardCellsCompanion.insert(
              boardId: bid,
              rowIndex: i ~/ 4,
              colIndex: i % 4,
              label: words[i],
              backgroundColor: Value(colors[i]),
              textColor: const Value('#FFFFFF')));
        }
        await db.updatePredictionWeight(profiles.first.id, 'more', 'please');
        await db.updatePredictionWeight(profiles.first.id, 'more', 'play');
        await db.updatePredictionWeight(profiles.first.id, 'more', 'drink');
        board = (await db.select(db.boards).get()).single;
      });
      var screen = 0;
      // A fresh app per screen, so nothing (an open sheet) carries over
      Widget app(Widget home) => RepaintBoundary(
            key: key,
            child: ProviderScope(
              key: ValueKey(screen++),
              overrides: allOverrides(db: db, symbols: sym, tts: tts),
              child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.light,
                  home: home),
            ),
          );
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await t
              .runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      await t.pumpWidget(app(const ProfileSelectionScreen()));
      await settle();
      await shot('1-profiles');

      await t.pumpWidget(app(CommunicationScreen(profile: profiles.first)));
      await settle();
      await t.tap(find.text('I').last);
      await t.pump();
      await t.tap(find.text('want').last);
      await t.pump();
      await t.tap(find.text('more').last);
      await settle();
      await shot('2-board');

      await t
          .pumpWidget(app(EditorScreen(board: board, profile: profiles.first)));
      await t.pump(const Duration(milliseconds: 400));
      await t.enterText(find.byType(TextField), '1234');
      await t.tap(find.text('Unlock'));
      await settle();
      await shot('3-editor');

      await t.tap(find.text('help').last);
      await t.pumpAndSettle();
      await shot('4-cell-editor');

      final steps = <String, Widget>{
        '5-onboarding-welcome': StepWelcome(onNext: () {}),
        '6-onboarding-profile': StepProfile(onNext: () {}, onBack: () {}),
        '7-onboarding-template': StepTemplate(onNext: () {}, onBack: () {}),
        '8-onboarding-personalize':
            StepPersonalize(onNext: () {}, onBack: () {}),
        '9-onboarding-done': const StepDone(),
      };
      for (final e in steps.entries) {
        await t.pumpWidget(app(Scaffold(body: e.value)));
        await settle();
        await shot(e.key);
      }

      await t.pumpWidget(const SizedBox());
      await t.pump(Duration.zero);
      await t.runAsync(db.close);
    });
  }
}
