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
  const alex = 1, sam = 2;

  setUp(() {
    backend = MemoryBackend();
    legacy = MemoryBackend();
    prefs = MemoryBackend();
  });

  test('a new PIN is stored as a salted hash, never as itself', () async {
    final pins = store();
    expect(await pins.hasPin(alex), isFalse);
    await pins.setPin(alex, '1234');

    final record = backend.values[PinStore.profileKey(alex)]!;
    expect(record, startsWith('v1\$n\$'));
    expect(record, isNot(contains('1234')));
    expect(await pins.verify(alex, '1234'), isTrue);
    expect(await pins.verify(alex, '4321'), isFalse);
    expect(await pins.verify(alex, ''), isFalse);

    // Same PIN, different salt
    await pins.setPin(sam, '1234');
    expect(backend.values[PinStore.profileKey(sam)], isNot(record));
  });

  test('each profile has its own PIN (#52)', () async {
    final pins = store();
    await pins.setPin(alex, '1111');
    await pins.setPin(sam, '2222');
    expect(await pins.verify(alex, '1111'), isTrue);
    expect(await pins.verify(alex, '2222'), isFalse);
    expect(await pins.verify(sam, '2222'), isTrue);
    expect(await pins.hasPin(3), isFalse, reason: 'a third profile has none');

    // Changing one leaves the other
    await pins.setPin(alex, '3333');
    expect(await store().verify(alex, '3333'), isTrue);
    expect(await store().verify(sam, '2222'), isTrue);
  });

  test('forgetting a profile removes only its PIN', () async {
    final pins = store();
    await pins.setPin(alex, '1111');
    await pins.setPin(sam, '2222');
    await pins.forget(alex);
    expect(await store().hasPin(alex), isFalse);
    expect(await store().verify(sam, '2222'), isTrue);
  });

  test("profiles from before #52 keep the device's PIN until changed",
      () async {
    legacy.values[PinStore.legacyKey] = '1234'; // v0.1.x
    expect(await store().verify(alex, '1234'), isTrue);
    expect(await store().verify(sam, '1234'), isTrue);

    await store().setPin(alex, '9999');
    expect(await store().verify(alex, '9999'), isTrue);
    expect(await store().verify(alex, '1234'), isFalse);
    expect(await store().verify(sam, '1234'), isTrue);
  });

  test('a v0.1.x PIN moves over once and the old item is deleted', () async {
    legacy.values[PinStore.legacyKey] = '1234';
    final pins = store();

    expect(await pins.hasPin(alex), isTrue);
    expect(await pins.verify(alex, '1234'), isTrue);
    expect(legacy.values, isEmpty, reason: 'old plain-text PIN deleted');
    expect(backend.values[PinStore.hashKey], isNot(contains('1234')));

    // A new app launch never touches the old storage again (no prompts)
    final readsBefore = legacy.reads;
    expect(await store().verify(alex, '1234'), isTrue);
    expect(legacy.reads, readsBefore);
  });

  test("an old PIN that can't be read means setting a new one", () async {
    legacy.values[PinStore.legacyKey] = '1234';
    legacy.failReads = true; // Deny on the Keychain prompt
    final pins = store();

    expect(await pins.hasPin(alex), isFalse);
    // Asked only once: opening Edit Mode again doesn't prompt again
    final reads = legacy.reads;
    expect(await store().hasPin(alex), isFalse);
    expect(legacy.reads, reads);

    await pins.setPin(alex, '5555');
    expect(await store().verify(alex, '5555'), isTrue);
  });

  test('a PIN that moved over still works if the old item cannot be deleted',
      () async {
    legacy.values[PinStore.legacyKey] = '1234';
    legacy.failDeletes = true;
    expect(await store().verify(alex, '1234'), isTrue);
    expect(await store().verify(alex, '1234'), isTrue);
  });

  test('a v0.1.x PIN with letters still unlocks, and says so', () async {
    legacy.values[PinStore.legacyKey] = 'ab12';
    final pins = store();
    expect(await pins.savedPinHasLetters(alex), isTrue);
    expect(await pins.verify(alex, 'ab12'), isTrue);
    expect(await pins.verify(alex, '1234'), isFalse);

    await pins.setPin(alex, '1234');
    expect(await pins.savedPinHasLetters(alex), isFalse);
  });

  test('with nothing saved anywhere there is no PIN', () async {
    final pins = store();
    expect(await pins.hasPin(alex), isFalse);
    expect(await pins.verify(alex, '1234'), isFalse);
    expect(await pins.savedPinHasLetters(alex), isFalse);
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
      final pins = ProviderContainerForTest().read();
      expect(await pins.verify(alex, '1234'), isTrue);
      await pins.setPin(sam, '2222');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PinStore.hashKey), startsWith('v1\$n\$'));
      expect(prefs.getString(PinStore.profileKey(sam)), startsWith('v1\$n\$'));
    });

    test('iOS and Android keep the hash in secure storage', () async {
      mockSecureStorage(storedPin: '1234');
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final pins = ProviderContainerForTest().read();
      expect(await pins.verify(alex, '1234'), isTrue);
      await pins.setPin(sam, '2222');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PinStore.hashKey), isNull);
      expect(await legacySecureStorage.read(key: PinStore.hashKey),
          startsWith('v1\$n\$'));
      expect(await legacySecureStorage.read(key: PinStore.profileKey(sam)),
          startsWith('v1\$n\$'));
    });
  });
}
