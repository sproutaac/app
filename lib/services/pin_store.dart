// pin_store.dart — the Edit Mode PINs (#44), one per profile (#52)
//
// The PIN keeps children from editing their own board; it isn't a bank
// password. It's stored as a salted hash, never as the PIN itself:
//   • macOS: in the app's sandboxed preferences. The Keychain ties items to
//     the app's code signature, and until v1.0 our Mac builds are ad-hoc
//     signed, so every update looked like a new app and macOS asked for the
//     login password before Edit Mode would open.
//   • iOS and Android: in secure storage (Keychain / Keystore), which works
//     without prompts there.
//
// v0.1.x saved the PIN itself in secure storage under `editor_pin`. The
// first time it's needed, that PIN is read once (on macOS this may show the
// Keychain prompt one last time), hashed, and the old item deleted. If it
// can't be read, the caregiver sets a new PIN instead of being locked out.

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the hash lives: a tiny key-value interface so tests can swap it.
abstract class PinBackend {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class PrefsPinBackend implements PinBackend {
  @override
  Future<String?> read(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> write(String key, String value) async =>
      (await SharedPreferences.getInstance()).setString(key, value);
  @override
  Future<void> delete(String key) async =>
      (await SharedPreferences.getInstance()).remove(key);
}

class SecurePinBackend implements PinBackend {
  const SecurePinBackend(this.storage);
  final FlutterSecureStorage storage;
  @override
  Future<String?> read(String key) => storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

/// The secure storage v0.1.x used. On macOS the login keychain, because the
/// data-protection keychain needs a signed entitlement.
const legacySecureStorage = FlutterSecureStorage(
  mOptions: MacOsOptions(useDataProtectionKeyChain: false),
);

class PinStore {
  PinStore({
    required this.backend,
    required this.legacy,
    required this.prefs,
    Random? random,
  }) : _random = random ?? Random.secure();

  /// Holds the hash.
  final PinBackend backend;

  /// Where v0.1.x kept the PIN itself.
  final PinBackend legacy;

  /// Remembers that the old PIN was already looked for (sandboxed prefs).
  final PinBackend prefs;

  final Random _random;

  /// The device-wide PIN from before #52 (and a v0.1.x PIN moved over)
  static const hashKey = 'editor_pin_hash';

  /// Each profile's own PIN (#52)
  static String profileKey(int profileId) => 'editor_pin_hash_$profileId';

  static const legacyKey = 'editor_pin';
  static const legacyCheckedKey = 'editor_pin_legacy_checked';
  static const _rounds = 10000;

  final Map<int, String> _cached = {};
  String? _deviceCached;

  /// The device-wide record, after moving a v0.1.x PIN over if there is one.
  Future<String?> _deviceRecord() async {
    if (_deviceCached != null) return _deviceCached;
    final saved = await backend.read(hashKey);
    if (saved != null) return _deviceCached = saved;
    // Look for the old PIN only once per install, so a Keychain prompt
    // that was denied doesn't come back every time Edit Mode opens
    if (await prefs.read(legacyCheckedKey) != null) return null;
    String? old;
    try {
      old = await legacy.read(legacyKey);
    } catch (_) {
      old = null; // denied or unreadable: a new PIN will be set
    }
    await prefs.write(legacyCheckedKey, '1');
    if (old == null || old.isEmpty) return null;
    final record = _hash(old);
    await backend.write(hashKey, record);
    await _deleteLegacy();
    return _deviceCached = record;
  }

  /// A profile's record: its own, or else the device's earlier PIN, so
  /// profiles from before #52 keep the PIN they had until it's changed.
  Future<String?> _record(int profileId) async {
    final mine = _cached[profileId] ?? await backend.read(profileKey(profileId));
    if (mine != null) return _cached[profileId] = mine;
    return _deviceRecord();
  }

  Future<void> _deleteLegacy() async {
    try {
      await legacy.delete(legacyKey);
    } catch (_) {
      // Harmless if it stays; it's never read again
    }
  }

  /// Whether this profile has a PIN (its own or the device's earlier one).
  Future<bool> hasPin(int profileId) async => await _record(profileId) != null;

  /// Whether the PIN has letters (set in v0.1.x, before #42), so the Enter
  /// PIN box must accept them.
  Future<bool> savedPinHasLetters(int profileId) async =>
      (await _record(profileId))?.startsWith('v1\$a\$') ?? false;

  Future<bool> verify(int profileId, String pin) async {
    final record = await _record(profileId);
    if (record == null) return false;
    final parts = record.split('\$');
    if (parts.length != 4 || parts[0] != 'v1') return false;
    final salt = base64Decode(parts[2]);
    return _constantTimeEquals(base64Encode(_digest(salt, pin)), parts[3]);
  }

  /// Sets or changes this profile's PIN.
  Future<void> setPin(int profileId, String pin) async {
    final record = _hash(pin);
    await backend.write(profileKey(profileId), record);
    _cached[profileId] = record;
    await prefs.write(legacyCheckedKey, '1');
  }

  /// Removes this profile's own PIN (when the profile is deleted).
  Future<void> forget(int profileId) async {
    _cached.remove(profileId);
    await backend.delete(profileKey(profileId));
  }

  String _hash(String pin) {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final kind = RegExp(r'^\d+$').hasMatch(pin) ? 'n' : 'a';
    return 'v1\$$kind\$${base64Encode(salt)}\$${base64Encode(_digest(salt, pin))}';
  }

  static List<int> _digest(List<int> salt, String pin) {
    var bytes = <int>[...salt, ...utf8.encode(pin)];
    for (var i = 0; i < _rounds; i++) {
      bytes = sha256.convert([...salt, ...bytes]).bytes;
    }
    return bytes;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

final pinStoreProvider = Provider<PinStore>((ref) {
  const secure = SecurePinBackend(legacySecureStorage);
  final prefs = PrefsPinBackend();
  final onMac = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  return PinStore(
    backend: onMac ? prefs : secure,
    legacy: secure,
    prefs: prefs,
  );
});
