// pin_store_test.dart — #44: the Edit Mode PIN as a salted hash, moved over
// once from where v0.1.x kept the PIN itself.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sprout_aac/services/pin_store.dart';

import '../helpers/test_helpers.dart';

class MemoryBackend implements PinBackend {
  MemoryBackend([Map<String, String>? values]) : values = values ?? {};
  final Map<String, String> values;
  int reads = 0;
  bool failReads = false;
  bool failDeletes = false;

  @override
  Future<String?> read(String key) async {
    reads++;
    if (failReads) throw Exception('denied'); // the Keychain prompt, refused
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async {
    if (failDeletes) throw Exception('denied');
    values.remove(key);
  }
}

/// Builds the app's real PinStore through its provider.
class ProviderContainerForTest {
  final _container = ProviderContainer();
  PinStore read() => _container.read(pinStoreProvider);
}

void main() {
  late MemoryBackend backend, legacy, prefs;
  PinStore store() => PinStore(backend: backend, legacy: legacy, prefs: prefs);

  setUp(() {
    backend = MemoryBackend();
    legacy = MemoryBackend();
    prefs = MemoryBackend();
  });

  test('a new PIN is stored as a salted hash, never as itself', () async {
    final pins = store();
    expect(await pins.hasPin(), isFalse);
    await pins.setPin('1234');

    final record = backend.values[PinStore.hashKey]!;
    expect(record, startsWith('v1\$n\$'));
    expect(record, isNot(contains('1234')));
    expect(await pins.verify('1234'), isTrue);
    expect(await pins.verify('4321'), isFalse);
    expect(await pins.verify(''), isFalse);

    // Same PIN, different salt
    final other = PinStore(backend: MemoryBackend(), legacy: legacy, prefs: prefs);
    await other.setPin('1234');
    expect((other.backend as MemoryBackend).values[PinStore.hashKey],
        isNot(record));
  });

  test('a fresh store reads the saved hash back', () async {
    await store().setPin('2468');
    final again = store();
    expect(await again.hasPin(), isTrue);
    expect(await again.verify('2468'), isTrue);
  });

  test('a v0.1.x PIN moves over once and the old item is deleted', () async {
    legacy.values[PinStore.legacyKey] = '1234';
    final pins = store();

    expect(await pins.hasPin(), isTrue);
    expect(await pins.verify('1234'), isTrue);
    expect(legacy.values, isEmpty, reason: 'old plain-text PIN deleted');
    expect(backend.values[PinStore.hashKey], isNot(contains('1234')));

    // A new app launch never touches the old storage again (no prompts)
    final readsBefore = legacy.reads;
    final next = store();
    expect(await next.verify('1234'), isTrue);
    expect(legacy.reads, readsBefore);
  });

  test("an old PIN that can't be read means setting a new one", () async {
    legacy.values[PinStore.legacyKey] = '1234';
    legacy.failReads = true; // Deny on the Keychain prompt
    final pins = store();

    expect(await pins.hasPin(), isFalse);
    // Asked only once: opening Edit Mode again doesn't prompt again
    final reads = legacy.reads;
    expect(await store().hasPin(), isFalse);
    expect(legacy.reads, reads);

    await pins.setPin('5555');
    expect(await store().verify('5555'), isTrue);
  });

  test('a PIN that moved over still works if the old item cannot be deleted',
      () async {
    legacy.values[PinStore.legacyKey] = '1234';
    legacy.failDeletes = true;
    expect(await store().verify('1234'), isTrue);
    expect(await store().verify('1234'), isTrue);
  });

  test('a v0.1.x PIN with letters still unlocks, and says so', () async {
    legacy.values[PinStore.legacyKey] = 'ab12';
    final pins = store();
    expect(await pins.savedPinHasLetters(), isTrue);
    expect(await pins.verify('ab12'), isTrue);
    expect(await pins.verify('1234'), isFalse);

    await pins.setPin('1234');
    expect(await pins.savedPinHasLetters(), isFalse);
  });

  test('with nothing saved anywhere there is no PIN', () async {
    final pins = store();
    expect(await pins.hasPin(), isFalse);
    expect(await pins.verify('1234'), isFalse);
    expect(await pins.savedPinHasLetters(), isFalse);
  });

  group('the real backends', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    setUp(() => SharedPreferences.setMockInitialValues({}));
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      clearSecureStorageMock();
    });

    test('macOS keeps the hash in preferences, not the Keychain', () async {
      mockSecureStorage(storedPin: '1234');
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final container = ProviderContainerForTest();
      final pins = container.read();
      expect(await pins.verify('1234'), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PinStore.hashKey), startsWith('v1\$n\$'));
    });

    test('iOS and Android keep the hash in secure storage', () async {
      mockSecureStorage(storedPin: '1234');
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final pins = ProviderContainerForTest().read();
      expect(await pins.verify('1234'), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PinStore.hashKey), isNull);
      expect(await legacySecureStorage.read(key: PinStore.hashKey),
          startsWith('v1\$n\$'));
    });
  });
}
