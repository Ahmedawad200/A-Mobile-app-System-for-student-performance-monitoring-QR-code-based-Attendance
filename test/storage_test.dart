import 'package:flutter_test/flutter_test.dart';
import 'package:qra/services/app_storage_service.dart';
import 'package:qra/services/storage_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  group('StorageKeys', () {
    test('theme key is non-empty', () {
      expect(StorageKeys.themeMode, isNotEmpty);
    });
    test('auth keys are non-empty', () {
      expect(StorageKeys.isLoggedIn, isNotEmpty);
      expect(StorageKeys.userEmail, isNotEmpty);
      expect(StorageKeys.userId, isNotEmpty);
    });
    test('teacher cache keys include faculty id', () {
      const fid = 'faculty_123';
      expect(StorageKeys.teacherCourses(fid), contains(fid));
      expect(StorageKeys.teacherSessions(fid), contains(fid));
      expect(StorageKeys.teacherStats(fid), contains(fid));
    });
    test('notif cache key includes user id', () {
      const uid = 'user_456';
      expect(StorageKeys.notifCache(uid), contains(uid));
    });
  });

  group('AppStorageService', () {
    const testKey = 'test_storage_key_';
    tearDown(() async {
      await AppStorageService.remove(testKey);
    });

    test('setString and getString round-trip', () async {
      const value = 'test_value_123';
      final set = await AppStorageService.setString(testKey, value);
      expect(set, isTrue);
      final get = await AppStorageService.getString(testKey);
      expect(get, value);
    });

    test('setBool and getBool round-trip', () async {
      final set = await AppStorageService.setBool(testKey, true);
      expect(set, isTrue);
      final get = await AppStorageService.getBool(testKey);
      expect(get, isTrue);
    });

    test('getString returns null for missing key', () async {
      final get = await AppStorageService.getString('nonexistent_key_xyz');
      expect(get, isNull);
    });

    test('remove clears value', () async {
      await AppStorageService.setString(testKey, 'x');
      await AppStorageService.remove(testKey);
      final get = await AppStorageService.getString(testKey);
      expect(get, isNull);
    });
  });
}
