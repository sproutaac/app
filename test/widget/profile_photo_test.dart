// profile_photo_test.dart — #43 profile photos
//
// The photo picker is faked (FakePhotoPicker hands back a file from a temp
// folder); copying, storing and showing run for real. File and Drift work
// runs in tester.runAsync so FakeAsync doesn't stall it.

import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/main.dart';
import 'package:sprout_aac/onboarding/onboarding.dart';
import 'package:sprout_aac/services/tts_service.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/screens/editor/editor_screen.dart';
import 'package:sprout_aac/services/symbol_service.dart';
import 'package:sprout_aac/widgets/profile/profile_photo.dart';

import '../helpers/test_helpers.dart';

// A real 1×1 PNG, so Image.file can decode it
const _png = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

class FakePhotoPicker implements PhotoPicker {
  FakePhotoPicker(this.source);
  final String? source;
  bool camera = false;
  bool? lastCamera;

  @override
  bool get hasCamera => camera;

  @override
  Future<String?> pick({required bool camera}) async {
    lastCamera = camera;
    return source;
  }
}

void main() {
  late Directory tmp;
  late Directory photos;
  late String picked;
  late AppDatabase db;
  late FakePhotoPicker picker;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() async {
    SharedPreferences.setMockInitialValues(
        {'last_backup_at': '2026-12-01T00:00:00.000Z'});
    tmp = Directory.systemTemp.createTempSync('sprout-photo-test');
    photos = Directory(p.join(tmp.path, 'custom_images'));
    picked = p.join(tmp.path, 'IMG_0001.PNG');
    File(picked).writeAsBytesSync(_png);
    db = makeTestDb();
    picker = FakePhotoPicker(picked);
    mockSecureStorage(storedPin: '1234');
  });

  tearDown(() async {
    clearSecureStorageMock();
    await db.close();
    tmp.deleteSync(recursive: true);
  });

  List<Override> overrides() {
    final symbols = MockSymbolService();
    stubSymbolService(symbols);
    return [
      dbProvider.overrideWithValue(db),
      symbolServiceProvider.overrideWithValue(symbols),
      photoPickerProvider.overrideWithValue(picker),
      photosDirProvider.overrideWithValue(() async => photos),
    ];
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester
          .runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  Future<ChildProfile> alex(WidgetTester tester) async =>
      (await tester.runAsync(() async => (await db.getAllProfiles()).single))!;

  Future<void> openEditor(WidgetTester tester) async {
    final profile = (await tester.runAsync(() async {
      final pid =
          await db.insertProfile(ChildProfilesCompanion.insert(name: 'Alex'));
      await db.insertBoard(BoardsCompanion.insert(
          childId: pid, name: 'Home', isHomeBoard: const Value(true)));
      return (await db.getAllProfiles()).single;
    }))!;
    final board =
        (await tester.runAsync(() => db.select(db.boards).get()))!.single;
    await tester.pumpWidget(ProviderScope(
      overrides: overrides(),
      child: MaterialApp(home: EditorScreen(board: board, profile: profile)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('Unlock'));
    await settle(tester);
  }

  Future<void> menuPhoto(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Photo for Alex'));
    await settle(tester);
  }

  testWidgets('Edit Mode sets a photo, copied into the app folder',
      (tester) async {
    await openEditor(tester);
    await menuPhoto(tester);

    expect(find.text('Take a photo'), findsNothing,
        reason: 'no camera on this device (the Mac)');
    expect(find.text('Remove photo'), findsNothing,
        reason: 'nothing to remove');
    expect(find.text('No photo for Alex yet'), findsOneWidget);
    // A centered dialog, not a sheet from the bottom
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    final dialog = tester.getRect(find.byType(Dialog));
    final screen = tester.getRect(find.byType(Scaffold).first);
    expect((dialog.center.dy - screen.center.dy).abs(), lessThan(2));
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);

    // It says it worked, with the new photo
    expect(find.text('Photo saved for Alex'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(SnackBar),
            matching: find.bySemanticsLabel('Photo of Alex')),
        findsOneWidget);

    final path = (await alex(tester)).avatarPath!;
    expect(p.isWithin(photos.path, path), isTrue);
    expect(p.extension(path), '.png');
    expect(File(path).readAsBytesSync(), _png);
    expect(picker.lastCamera, isFalse);
    expect(File(picked).existsSync(), isTrue,
        reason: 'the original is untouched');
    await finish(tester);
  });

  testWidgets('a new photo replaces the old file; Remove clears it',
      (tester) async {
    picker.camera = true;
    await openEditor(tester);
    await menuPhoto(tester);
    await tester.tap(find.text('Take a photo'));
    await settle(tester);
    expect(picker.lastCamera, isTrue);
    final first = (await alex(tester)).avatarPath!;

    await menuPhoto(tester);
    // The sheet shows the photo being replaced
    expect(find.text("Alex's photo"), findsOneWidget);
    final shown =
        tester.widget<ProfilePhoto>(find.byKey(const Key('current-photo')));
    expect(shown.path, first);
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    final second = (await alex(tester)).avatarPath!;
    expect(second, isNot(first));
    expect(File(first).existsSync(), isFalse, reason: 'old copy deleted');

    await menuPhoto(tester);
    await tester.tap(find.text('Remove photo'));
    await settle(tester);
    expect(find.text('Photo removed for Alex'), findsOneWidget);
    expect((await alex(tester)).avatarPath, isNull);
    expect(File(second).existsSync(), isFalse);
    await finish(tester);
  });

  testWidgets("Edit Mode's menu shows the current photo", (tester) async {
    await openEditor(tester);
    await menuPhoto(tester);
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    final path = (await alex(tester)).avatarPath!;

    await tester.tap(find.byTooltip('More options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final inMenu = tester.widget<ProfilePhoto>(find.descendant(
        of: find.widgetWithText(PopupMenuItem<String>, 'Photo for Alex'),
        matching: find.byType(ProfilePhoto)));
    expect(inMenu.path, path);
    await finish(tester);
  });

  testWidgets('Cancel closes the photo dialog', (tester) async {
    await openEditor(tester);
    await menuPhoto(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.byType(Dialog), findsNothing);
    expect((await alex(tester)).avatarPath, isNull);
    await finish(tester);
  });

  testWidgets('cancelling the picker changes nothing', (tester) async {
    picker = FakePhotoPicker(null);
    await openEditor(tester);
    await menuPhoto(tester);
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    expect((await alex(tester)).avatarPath, isNull);
    await finish(tester);
  });

  testWidgets('a photo can be added in setup and is kept with the profile',
      (tester) async {
    late ProviderContainer container;
    await tester.pumpWidget(ProviderScope(
      overrides: overrides(),
      child: Consumer(builder: (context, ref, _) {
        container = ProviderScope.containerOf(context);
        return MaterialApp(
            home: Scaffold(body: StepProfile(onNext: () {}, onBack: () {})));
      }),
    ));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Alex');
    await tester.tap(find.text('Add a photo (optional)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await settle(tester);
    expect(find.text('Change photo'), findsOneWidget);
    expect(container.read(onboardingProvider).photoPath, picked);

    // The last screen makes the profile and copies the photo in
    await tester.pumpWidget(const SizedBox());
    final tts = MockTtsService();
    stubTtsService(tts);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...overrides(),
        ttsServiceProvider.overrideWithValue(tts),
        onboardingProvider.overrideWith((ref) => OnboardingNotifier()
          ..setChildName('Alex')
          ..setPhoto(picked)),
      ],
      child: const MaterialApp(home: Scaffold(body: StepDone())),
    ));
    await tester.pump(const Duration(milliseconds: 250));
    await settle(tester);

    final path = (await alex(tester)).avatarPath!;
    expect(p.isWithin(photos.path, path), isTrue);
    await finish(tester);
  });

  testWidgets('a missing photo falls back to the first letter', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ProfilePhoto(name: 'sam', path: '/nowhere/gone.png'),
      ),
    ));
    await settle(tester);
    expect(find.text('S'), findsOneWidget);
  });

  testWidgets('no photo shows the first letter', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ProfilePhoto(name: 'Émile', path: null)),
    ));
    expect(find.text('É'), findsOneWidget);
  });

  test('forgetPhoto never deletes files outside the app folder', () {
    final outside = File(p.join(tmp.path, 'family.jpg'))..writeAsBytesSync([1]);
    forgetPhoto(outside.path, photos);
    expect(outside.existsSync(), isTrue);
  });

  test('keepPhoto keeps a known extension and defaults to .jpg', () async {
    final odd = File(p.join(tmp.path, 'photo.bin'))..writeAsBytesSync([1, 2]);
    final kept = await keepPhoto(odd.path, photos, 7);
    expect(p.basename(kept), startsWith('avatar-7-'));
    expect(p.extension(kept), '.jpg');
    expect(File(kept).readAsBytesSync(), [1, 2]);
  });
}
