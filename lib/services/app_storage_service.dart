import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Central service for non-sensitive app storage (theme, onboarding, cache, notifications).
/// Uses a single cached [SharedPreferences] instance to avoid repeated getInstance() calls
/// and timeouts on slow devices. All access is async and guarded with timeouts.
abstract final class AppStorageService {
  static SharedPreferences? _prefs;
  static bool _initializing = false;
  static final Completer<SharedPreferences?> _initCompleter = Completer<SharedPreferences?>();

  /// Timeout for loading SharedPreferences (avoids hanging on slow devices).
  static const Duration _loadTimeout = Duration(seconds: 10);

  /// Ensures SharedPreferences is loaded. Call once at app start (optional).
  static Future<void> ensureInitialized() async {
    if (_prefs != null) return;
    if (_initializing) {
      await _initCompleter.future.timeout(_loadTimeout);
      return;
    }
    _initializing = true;
    try {
      _prefs = await SharedPreferences.getInstance().timeout(
        _loadTimeout,
        onTimeout: () {
          if (kDebugMode) debugPrint('⚠️ AppStorageService: getInstance timeout');
          throw TimeoutException('SharedPreferences load timeout', _loadTimeout);
        },
      );
      if (!_initCompleter.isCompleted) _initCompleter.complete(_prefs);
    } catch (e) {
      if (kDebugMode) debugPrint('❌ AppStorageService init error: $e');
      if (!_initCompleter.isCompleted) _initCompleter.complete(null);
    } finally {
      _initializing = false;
    }
  }

  static Future<SharedPreferences?> _getPrefs() async {
    if (_prefs != null) return _prefs;
    if (_initializing) {
      return _initCompleter.future.timeout(_loadTimeout);
    }
    await ensureInitialized();
    return _prefs;
  }

  // ——— String ———
  static Future<String?> getString(String key) async {
    try {
      final prefs = await _getPrefs();
      return prefs?.getString(key);
    } catch (e) {
      if (kDebugMode) debugPrint('AppStorage getString($key) error: $e');
      return null;
    }
  }

  static Future<bool> setString(String key, String value) async {
    try {
      final prefs = await _getPrefs();
      return await prefs?.setString(key, value) ?? false;
    } catch (e) {
      if (kDebugMode) debugPrint('AppStorage setString($key) error: $e');
      return false;
    }
  }

  // ——— Bool ———
  static Future<bool?> getBool(String key) async {
    try {
      final prefs = await _getPrefs();
      return prefs?.getBool(key);
    } catch (e) {
      if (kDebugMode) debugPrint('AppStorage getBool($key) error: $e');
      return null;
    }
  }

  static Future<bool> setBool(String key, bool value) async {
    try {
      final prefs = await _getPrefs();
      return await prefs?.setBool(key, value) ?? false;
    } catch (e) {
      if (kDebugMode) debugPrint('AppStorage setBool($key) error: $e');
      return false;
    }
  }

  // ——— String list ———
  static Future<List<String>?> getStringList(String key) async {
    try {
      final prefs = await _getPrefs();
      return prefs?.getStringList(key);
    } catch (e) {
      if (kDebugMode) debugPrint('AppStorage getStringList($key) error: $e');
      return null;
    }
  }

  static Future<bool> setStringList(String key, List<String> value) async {
    try {
      final prefs = await _getPrefs();
      return await prefs?.setStringList(key, value) ?? false;
    } catch (e) {
      if (kDebugMode) debugPrint('AppStorage setStringList($key) error: $e');
      return false;
    }
  }

  // ——— Remove / Clear ———
  static Future<bool> remove(String key) async {
    try {
      final prefs = await _getPrefs();
      return await prefs?.remove(key) ?? false;
    } catch (e) {
      if (kDebugMode) debugPrint('AppStorage remove($key) error: $e');
      return false;
    }
  }

  /// Removes multiple keys. Used e.g. on logout for cache cleanup.
  static Future<void> removeKeys(Iterable<String> keys) async {
    final prefs = await _getPrefs();
    if (prefs == null) return;
    for (final key in keys) {
      try {
        await prefs.remove(key);
      } catch (e) {
        if (kDebugMode) debugPrint('AppStorage removeKeys($key) error: $e');
      }
    }
  }
}
