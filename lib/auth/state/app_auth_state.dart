import 'package:flutter/foundation.dart';

import '../../services/auth_service.dart';

/// Single source of truth for app auth state.
/// Updated on login (in-memory + storage) and logout; read from storage on app start.
/// The root widget uses this to show Student/Teacher home or AuthWrapper without
/// depending on navigation or storage timing after login+biometric.
class AppAuthState extends ChangeNotifier {
  bool _loading = true;
  bool _isLoggedIn = false;
  Map<String, String?> _userData = {};

  bool get loading => _loading;
  bool get isLoggedIn => _isLoggedIn;
  Map<String, String?> get userData => Map.unmodifiable(_userData);

  /// Call once at app start to hydrate from secure storage.
  Future<void> loadFromStorage() async {
    assert(_loading, 'loadFromStorage should only run once');
    try {
      final results = await Future.wait([
        AuthService.isLoggedIn(),
        AuthService.hasSeenOnboarding(),
      ]);
      final isLoggedIn = results[0];
      final hasSeenOnboarding = results[1];

      if (isLoggedIn) {
        final userData = await AuthService.getLoginData();
        final role = userData['role'];
        final userId = userData['userId'];
        if (role == null || userId == null || role.isEmpty || userId.isEmpty) {
          await AuthService.clearLoginSession();
          _isLoggedIn = false;
          _hasSeenOnboarding = hasSeenOnboarding;
          _userData = {};
          return;
        }
        _isLoggedIn = true;
        _hasSeenOnboarding = true;
        _userData = userData;
      } else {
        _isLoggedIn = false;
        _hasSeenOnboarding = hasSeenOnboarding;
        _userData = {};
      }
    } catch (e) {
      if (kDebugMode) debugPrint('AppAuthState loadFromStorage error: $e');
      _isLoggedIn = false;
      _hasSeenOnboarding = false;
      _userData = {};
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  bool _hasSeenOnboarding = false;
  bool get hasSeenOnboarding => _hasSeenOnboarding;

  /// Call after successful login (session already persisted). Updates in-memory state
  /// so the root immediately shows Student/Teacher home without reading storage.
  void setLoggedIn({
    required String role,
    required String userName,
    required String email,
    required String userId,
  }) {
    _loading = false;
    _isLoggedIn = true;
    _hasSeenOnboarding = true;
    _userData = {
      'role': role,
      'userName': userName,
      'email': email,
      'userId': userId,
      'studentId': role == 'student' ? userId : null,
      'facultyId': role == 'faculty' ? userId : null,
      'taId': role == 'teacher_assistant' ? userId : null,
    };
    notifyListeners();
  }

  /// Call after logout (session already cleared). Root will show AuthWrapper.
  void setLoggedOut() {
    _loading = false;
    _isLoggedIn = false;
    _userData = {};
    notifyListeners();
  }

  /// If in-memory state says not logged in, re-check storage once (e.g. after login
  /// so we recover if the UI showed AuthWrapper before state propagated).
  Future<void> applyStoredSessionIfLoggedIn() async {
    if (_isLoggedIn) return;
    try {
      final isLoggedIn = await AuthService.isLoggedIn();
      if (!isLoggedIn) return;
      final userData = await AuthService.getLoginData();
      final role = userData['role'];
      final userId = userData['userId'];
      if (role == null || userId == null || role.isEmpty || userId.isEmpty) return;
      _isLoggedIn = true;
      _hasSeenOnboarding = true;
      _userData = Map.from(userData);
      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('AppAuthState applyStoredSessionIfLoggedIn: $e');
    }
  }
}
