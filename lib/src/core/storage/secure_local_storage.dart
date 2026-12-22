import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stores the Supabase session in platform secure storage (Keychain /
/// Android Keystore) instead of plaintext SharedPreferences.
///
/// Also migrates an existing SharedPreferences session once, then removes the
/// plaintext copy so already-signed-in users are not logged out by the upgrade.
class SecureLocalStorage extends LocalStorage {
  SecureLocalStorage({
    required this.persistSessionKey,
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? const FlutterSecureStorage();

  final String persistSessionKey;
  final FlutterSecureStorage _storage;

  Future<SharedPreferences> _preferences() => SharedPreferences.getInstance();

  @override
  Future<void> initialize() async {
    final prefs = await _preferences();
    final legacy = prefs.getString(persistSessionKey);
    if (legacy == null) return;

    final alreadyStored = await _storage.containsKey(key: persistSessionKey);
    if (!alreadyStored) {
      await _storage.write(key: persistSessionKey, value: legacy);
    }
    await prefs.remove(persistSessionKey);
  }

  @override
  Future<bool> hasAccessToken() {
    return _storage.containsKey(key: persistSessionKey);
  }

  @override
  Future<String?> accessToken() {
    return _storage.read(key: persistSessionKey);
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    await _storage.write(key: persistSessionKey, value: persistSessionString);
    final prefs = await _preferences();
    if (prefs.containsKey(persistSessionKey)) {
      await prefs.remove(persistSessionKey);
    }
  }

  @override
  Future<void> removePersistedSession() async {
    await _storage.delete(key: persistSessionKey);
    final prefs = await _preferences();
    if (prefs.containsKey(persistSessionKey)) {
      await prefs.remove(persistSessionKey);
    }
  }
}
