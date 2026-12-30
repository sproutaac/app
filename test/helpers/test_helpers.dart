import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sprout_aac/main.dart';
import 'package:sprout_aac/models/database.dart';
import 'package:sprout_aac/services/symbol_service.dart';
import 'package:sprout_aac/services/tts_service.dart';

// ── Mocks ───────────────────────────────────────────────────────────────────

class MockSymbolService extends Mock implements SymbolService {}

class MockTtsService extends Mock implements TtsService {}

// ── Database ─────────────────────────────────────────────────────────────────

AppDatabase makeTestDb() => AppDatabase.forTesting(NativeDatabase.memory());

// ── Provider overrides ────────────────────────────────────────────────────────

List<Override> dbOverride(AppDatabase db) => [dbProvider.overrideWithValue(db)];

List<Override> allOverrides({
  required AppDatabase db,
  required MockSymbolService symbols,
  required MockTtsService tts,
}) =>
    [
      dbProvider.overrideWithValue(db),
      symbolServiceProvider.overrideWithValue(symbols),
      ttsServiceProvider.overrideWithValue(tts),
    ];

// ── Stub helpers ─────────────────────────────────────────────────────────────

void stubSymbolService(MockSymbolService svc,
    {List<AacSymbol> results = const []}) {
  when(() => svc.search(any())).thenAnswer((_) async => results);
  when(() => svc.getById(any())).thenAnswer((_) async => null);
  when(() => svc.initialize()).thenAnswer((_) async {});
}

void stubTtsService(MockTtsService svc) {
  when(() => svc.initialize(
        rate: any(named: 'rate'),
        pitch: any(named: 'pitch'),
        volume: any(named: 'volume'),
        voiceIdentifier: any(named: 'voiceIdentifier'),
      )).thenAnswer((_) async {});
  when(() => svc.speak(any())).thenAnswer((_) async {});
  when(() => svc.stop()).thenAnswer((_) async {});
  when(() => svc.applySettings(
        rate: any(named: 'rate'),
        pitch: any(named: 'pitch'),
        volume: any(named: 'volume'),
        voiceIdentifier: any(named: 'voiceIdentifier'),
      )).thenAnswer((_) async {});
  when(() => svc.getAvailableVoices()).thenAnswer((_) async => []);
  when(() => svc.dispose()).thenReturn(null);
}

// ── FlutterSecureStorage mock ─────────────────────────────────────────────────
// Mocks the platform channel used by FlutterSecureStorage in widget tests.

/// [storedPin] is a PIN saved the v0.1.x way (the PIN itself under
/// `editor_pin`); PinStore moves it to a hash the first time it's needed.
/// Keys are kept, so writes can be read back.
void mockSecureStorage({String? storedPin}) {
  final values = <String, String>{if (storedPin != null) 'editor_pin': storedPin};
  const channel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
    final key = (call.arguments as Map?)?['key'] as String?;
    switch (call.method) {
      case 'read':
        return values[key];
      case 'write':
        values[key!] = (call.arguments as Map)['value'] as String;
        return null;
      case 'delete':
        values.remove(key);
        return null;
      case 'containsKey':
        return values.containsKey(key);
      default:
        return null;
    }
  });
}

void clearSecureStorageMock() {
  const channel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null);
}
