import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/storage/secure_local_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = 'sb-test-auth-token';

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'migrates a legacy SharedPreferences session into secure storage',
    () async {
      SharedPreferences.setMockInitialValues({key: 'legacy-session'});
      final storage = SecureLocalStorage(persistSessionKey: key);

      await storage.initialize();

      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), 'legacy-session');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(key), isFalse);
    },
  );

  test('persists, reads, and removes the session securely', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = SecureLocalStorage(persistSessionKey: key);
    await storage.initialize();

    expect(await storage.hasAccessToken(), isFalse);
    await storage.persistSession('secure-session');
    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), 'secure-session');

    await storage.removePersistedSession();
    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
  });

  test('keeps an existing secure session over a legacy value', () async {
    SharedPreferences.setMockInitialValues({key: 'legacy-session'});
    FlutterSecureStorage.setMockInitialValues({key: 'secure-session'});
    final storage = SecureLocalStorage(persistSessionKey: key);

    await storage.initialize();

    expect(await storage.accessToken(), 'secure-session');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(key), isFalse);
  });
}
