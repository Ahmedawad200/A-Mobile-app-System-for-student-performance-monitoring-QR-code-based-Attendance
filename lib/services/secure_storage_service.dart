import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:math';

import 'app_storage_service.dart';

/// Secure storage for sensitive data (session, credentials).
/// Uses platform secure storage with [AppStorageService] fallback when secure storage fails,
/// so all storage goes through a single cached preferences instance (no repeated getInstance).
class SecureStorageService {
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
      resetOnError: true,
    ),
  );

  static bool _initialized = true;

  static Future<void> initialize() async {
    await AppStorageService.ensureInitialized();
    _initialized = true;
    if (kDebugMode) debugPrint('✅ SecureStorageService initialized');
  }

  static Future<String?> getString(String key) async {
    if (!_initialized) return null;
    try {
      var s = await _secureStorage.read(key: key);
      s ??= await AppStorageService.getString(key);
      return s;
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage getString error: $e');
      return await AppStorageService.getString(key);
    }
  }

  static Future<bool> setString(String key, String value) async {
    if (!_initialized) return false;
    try {
      await _secureStorage.write(key: key, value: value);
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage setString error: $e');
    }
    return await AppStorageService.setString(key, value);
  }

  static Future<int?> getInt(String key) async {
    if (!_initialized) return null;
    try {
      final s = await _secureStorage.read(key: key);
      if (s == null) return null;
      return int.tryParse(s);
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage getInt error: $e');
      return null;
    }
  }

  static Future<bool> setInt(String key, int value) async {
    if (!_initialized) return false;
    try {
      await _secureStorage.write(key: key, value: value.toString());
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage setInt error: $e');
      return false;
    }
  }

  static Future<bool?> getBool(String key) async {
    if (!_initialized) return null;
    try {
      var s = await _secureStorage.read(key: key);
      if (s == null) return await AppStorageService.getBool(key);
      return s == '1' || s.toLowerCase() == 'true';
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage getBool error: $e');
      return await AppStorageService.getBool(key);
    }
  }

  static Future<bool> setBool(String key, bool value) async {
    if (!_initialized) return false;
    try {
      await _secureStorage.write(key: key, value: value ? '1' : '0');
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage setBool error: $e');
    }
    return await AppStorageService.setBool(key, value);
  }

  static Future<bool> remove(String key) async {
    if (!_initialized) return false;
    try {
      await _secureStorage.delete(key: key);
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage remove error: $e');
    }
    return await AppStorageService.remove(key);
  }

  static Future<bool> removeWhere(
      bool Function(String key, dynamic value) test) async {
    if (!_initialized) return false;
    try {
      final all = await _secureStorage.readAll();
      for (final entry in all.entries) {
        if (test(entry.key, entry.value)) {
          await _secureStorage.delete(key: entry.key);
        }
      }
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage removeWhere error: $e');
      return false;
    }
  }

  /// Returns an existing DB encryption key from secure storage or
  /// creates a new random key and stores it securely.
  static Future<String> getOrCreateDbKey(String key, {int bytes = 32}) async {
    if (!_initialized) {
      await initialize();
    }
    try {
      final existing = await _secureStorage.read(key: key);
      if (existing != null && existing.isNotEmpty) {
        return existing;
      }
      final random = Random.secure();
      final data = List<int>.generate(bytes, (_) => random.nextInt(256));
      final generated = base64UrlEncode(data);
      await _secureStorage.write(key: key, value: generated);
      return generated;
    } catch (e) {
      if (kDebugMode) debugPrint('SecureStorage getOrCreateDbKey error: $e');
      rethrow;
    }
  }
}
