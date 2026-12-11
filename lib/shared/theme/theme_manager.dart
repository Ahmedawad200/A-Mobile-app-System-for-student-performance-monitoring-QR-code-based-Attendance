import 'package:flutter/material.dart';

import '../../services/app_storage_service.dart';
import '../../services/storage_keys.dart';

/// Manages app theme (light/dark mode) state and persistence.
/// Uses [AppStorageService] (cached SharedPreferences) for reliable, fast access.
class ThemeManager extends ChangeNotifier {
  ThemeMode _themeMode =
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light;

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  ThemeManager() {
    _loadThemeMode();
  }

  Future<void> _loadThemeMode() async {
    final isDark = await AppStorageService.getBool(StorageKeys.themeMode);
    _themeMode = (isDark == true) ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    _themeMode =
        _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    await AppStorageService.setBool(StorageKeys.themeMode, _themeMode == ThemeMode.dark);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await AppStorageService.setBool(StorageKeys.themeMode, mode == ThemeMode.dark);
    notifyListeners();
  }
}
