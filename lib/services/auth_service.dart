import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:bcrypt/bcrypt.dart';

import '../shared/utils/student_utils.dart';
import '../shared/security/security_guard.dart';
import 'secure_storage_service.dart';
import 'storage_keys.dart';

class AuthService {
  static const String _sessionExpiryKey = 'session_expiry_ts';
  static const Duration _sessionLifetime = Duration(hours: 4);
  static const Duration _sensitiveActionWindow = Duration(minutes: 15);
  // Secure storage for tokens and credentials
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
  );

  // Save login session
  static Future<void> saveLoginSession({
    required String email,
    required String role,
    required String userId,
    required String userName,
    String? studentId,
    String? facultyId,
    String? taId,
  }) async {
    final expiry = DateTime.now().add(_sessionLifetime);
    await SecureStorageService.setBool(StorageKeys.isLoggedIn, true);
    await SecureStorageService.setString(StorageKeys.userEmail, email);
    await SecureStorageService.setString(StorageKeys.userRole, role);
    await SecureStorageService.setString(StorageKeys.userId, userId);
    await SecureStorageService.setString(StorageKeys.userName, userName);
    await SecureStorageService.setString(
      _sessionExpiryKey,
      expiry.millisecondsSinceEpoch.toString(),
    );
    await markSensitiveReauthNow();

    if (studentId != null) await SecureStorageService.setString(StorageKeys.studentId, studentId);
    if (facultyId != null) await SecureStorageService.setString(StorageKeys.facultyId, facultyId);
    if (taId != null) await SecureStorageService.setString(StorageKeys.taId, taId);

    if (kDebugMode) {
      debugPrint(
        '✅ Login session saved for: ${SecurityGuard.redact(email)}',
      );
    }
  }

  static Future<void> markSensitiveReauthNow() async {
    final now = DateTime.now().millisecondsSinceEpoch.toString();
    await SecureStorageService.setString(StorageKeys.lastSensitiveAuthAt, now);
  }

  static Future<bool> canRunSensitiveAction() async {
    final loggedIn = await isLoggedIn();
    if (!loggedIn) return false;
    final raw = await SecureStorageService.getString(StorageKeys.lastSensitiveAuthAt);
    if (raw == null || raw.isEmpty) return false;
    final ts = int.tryParse(raw);
    if (ts == null) return false;
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    return DateTime.now().difference(dt) <= _sensitiveActionWindow;
  }

  // ============== ONBOARDING FLAG ==============

  static Future<void> setHasSeenOnboarding() async {
    await SecureStorageService.setBool(StorageKeys.hasSeenOnboarding, true);
  }

  static Future<bool> hasSeenOnboarding() async {
    return (await SecureStorageService.getBool(StorageKeys.hasSeenOnboarding)) ?? false;
  }

  // Check if user is logged in
  static Future<bool> isLoggedIn() async {
    final isLoggedIn = (await SecureStorageService.getBool(StorageKeys.isLoggedIn)) ?? false;
    if (!isLoggedIn) return false;

    final expiryRaw = await SecureStorageService.getString(_sessionExpiryKey);
    if (expiryRaw == null || expiryRaw.isEmpty) return false;
    final expiryMillis = int.tryParse(expiryRaw);
    if (expiryMillis == null) return false;
    final expiry = DateTime.fromMillisecondsSinceEpoch(expiryMillis);
    final valid = DateTime.now().isBefore(expiry);
    if (valid) {
      // Sliding session window while the app is actively used.
      final nextExpiry = DateTime.now().add(_sessionLifetime);
      await SecureStorageService.setString(
        _sessionExpiryKey,
        nextExpiry.millisecondsSinceEpoch.toString(),
      );
    }
    return valid;
  }

  // Get saved login data
  static Future<Map<String, String?>> getLoginData() async {
    return {
      'email': await SecureStorageService.getString(StorageKeys.userEmail),
      'role': await SecureStorageService.getString(StorageKeys.userRole),
      'userId': await SecureStorageService.getString(StorageKeys.userId),
      'userName': await SecureStorageService.getString(StorageKeys.userName),
      'studentId': await SecureStorageService.getString(StorageKeys.studentId),
      'facultyId': await SecureStorageService.getString(StorageKeys.facultyId),
      'taId': await SecureStorageService.getString(StorageKeys.taId),
    };
  }

  /// Single source for current student ID (saved or derived from email).
  static Future<String?> getCurrentStudentId() async {
    final data = await getLoginData();
    final saved = data['studentId'];
    if (saved != null && saved.isNotEmpty) return saved;
    final email = data['email'] ?? '';
    if (email.isEmpty) return null;
    final id = StudentUtils.getStudentIdFromEmail(email);
    return id.isEmpty ? null : id;
  }

  /// Current student display name (saved or derived from email).
  static Future<String?> getCurrentStudentName() async {
    final data = await getLoginData();
    final saved = data['userName'];
    if (saved != null && saved.isNotEmpty) return saved;
    final email = data['email'] ?? '';
    if (email.isEmpty) return null;
    final name = StudentUtils.getStudentNameFromEmail(email);
    return name.isEmpty ? null : name;
  }

  // Clear login session (logout)
  static Future<void> clearLoginSession() async {
    // Save remember me data before clearing (use AppStorage for consistency)
    final rememberStudent = (await SecureStorageService.getBool(StorageKeys.rememberMeStudent)) ?? false;
    final rememberFaculty = (await SecureStorageService.getBool(StorageKeys.rememberMeFaculty)) ?? false;
    final rememberTA = (await SecureStorageService.getBool(StorageKeys.rememberMeTA)) ?? false;
    final savedIdStudent = await SecureStorageService.getString(StorageKeys.rememberedIdStudent);
    final savedIdFaculty = await SecureStorageService.getString(StorageKeys.rememberedIdFaculty);
    final savedIdTA = await SecureStorageService.getString(StorageKeys.rememberedIdTA);
    final savedPwdStudent = await _secureStorage.read(key: StorageKeys.rememberedPasswordStudent);
    final savedPwdFaculty = await _secureStorage.read(key: StorageKeys.rememberedPasswordFaculty);
    final savedPwdTA = await _secureStorage.read(key: StorageKeys.rememberedPasswordTA);

    // Clear session data
    await SecureStorageService.remove(StorageKeys.isLoggedIn);
    await SecureStorageService.remove(StorageKeys.userEmail);
    await SecureStorageService.remove(StorageKeys.userRole);
    await SecureStorageService.remove(StorageKeys.userId);
    await SecureStorageService.remove(StorageKeys.userName);
    await SecureStorageService.remove(StorageKeys.studentId);
    await SecureStorageService.remove(StorageKeys.facultyId);
    await SecureStorageService.remove(StorageKeys.taId);
    await SecureStorageService.remove(_sessionExpiryKey);

    // Restore remember me data
    if (rememberStudent && savedIdStudent != null) {
      await SecureStorageService.setBool(StorageKeys.rememberMeStudent, true);
      await SecureStorageService.setString(StorageKeys.rememberedIdStudent, savedIdStudent);
      if (savedPwdStudent != null && savedPwdStudent.isNotEmpty) {
        await _secureStorage.write(
          key: StorageKeys.rememberedPasswordStudent,
          value: savedPwdStudent,
        );
      }
    }
    if (rememberFaculty && savedIdFaculty != null) {
      await SecureStorageService.setBool(StorageKeys.rememberMeFaculty, true);
      await SecureStorageService.setString(StorageKeys.rememberedIdFaculty, savedIdFaculty);
      if (savedPwdFaculty != null && savedPwdFaculty.isNotEmpty) {
        await _secureStorage.write(
          key: StorageKeys.rememberedPasswordFaculty,
          value: savedPwdFaculty,
        );
      }
    }
    if (rememberTA && savedIdTA != null) {
      await SecureStorageService.setBool(StorageKeys.rememberMeTA, true);
      await SecureStorageService.setString(StorageKeys.rememberedIdTA, savedIdTA);
      if (savedPwdTA != null && savedPwdTA.isNotEmpty) {
        await _secureStorage.write(
          key: StorageKeys.rememberedPasswordTA,
          value: savedPwdTA,
        );
      }
    }

    if (kDebugMode) debugPrint('✅ Login session cleared');
  }

  // Save remembered ID/email for a specific role (single source: SecureStorage with fallback).
  static Future<void> saveRememberedEmail({
    required String email,
    required String role,
  }) async {
    if (email.trim().isEmpty) return;
    String boolKey, idKey;
    switch (role) {
      case 'student':
        boolKey = StorageKeys.rememberMeStudent;
        idKey = StorageKeys.rememberedIdStudent;
        break;
      case 'faculty':
        boolKey = StorageKeys.rememberMeFaculty;
        idKey = StorageKeys.rememberedIdFaculty;
        break;
      case 'teacher_assistant':
        boolKey = StorageKeys.rememberMeTA;
        idKey = StorageKeys.rememberedIdTA;
        break;
      default:
        return;
    }
    try {
      await SecureStorageService.setBool(boolKey, true);
      await SecureStorageService.setString(idKey, email.trim());
      if (kDebugMode) {
        debugPrint(
          '✅ ID/Email saved for role: $role - ${SecurityGuard.redact(email)}',
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error saving Remember Me: $e');
    }
  }

  // Save remembered password for a specific role in secure encrypted storage only.
  static Future<void> saveRememberedPassword({
    required String password,
    required String role,
  }) async {
    if (password.trim().isEmpty) return;
    String passwordKey;
    switch (role) {
      case 'student':
        passwordKey = StorageKeys.rememberedPasswordStudent;
        break;
      case 'faculty':
        passwordKey = StorageKeys.rememberedPasswordFaculty;
        break;
      case 'teacher_assistant':
        passwordKey = StorageKeys.rememberedPasswordTA;
        break;
      default:
        return;
    }
    try {
      await _secureStorage.write(key: passwordKey, value: password.trim());
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error saving remembered password: $e');
    }
  }

  // Get remembered password for a specific role from secure encrypted storage.
  static Future<String?> getRememberedPassword(String role) async {
    String passwordKey;
    switch (role) {
      case 'student':
        passwordKey = StorageKeys.rememberedPasswordStudent;
        break;
      case 'faculty':
        passwordKey = StorageKeys.rememberedPasswordFaculty;
        break;
      case 'teacher_assistant':
        passwordKey = StorageKeys.rememberedPasswordTA;
        break;
      default:
        return null;
    }
    try {
      final pwd = await _secureStorage.read(key: passwordKey);
      return (pwd != null && pwd.isNotEmpty) ? pwd : null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading remembered password: $e');
      return null;
    }
  }

  // Get remembered ID/email for a specific role.
  static Future<String?> getRememberedEmail(String role) async {
    String boolKey, idKey;
    switch (role) {
      case 'student':
        boolKey = StorageKeys.rememberMeStudent;
        idKey = StorageKeys.rememberedIdStudent;
        break;
      case 'faculty':
        boolKey = StorageKeys.rememberMeFaculty;
        idKey = StorageKeys.rememberedIdFaculty;
        break;
      case 'teacher_assistant':
        boolKey = StorageKeys.rememberMeTA;
        idKey = StorageKeys.rememberedIdTA;
        break;
      default:
        return null;
    }
    try {
      final isRemembered = (await SecureStorageService.getBool(boolKey)) ?? false;
      final savedId = await SecureStorageService.getString(idKey);
      return (isRemembered && savedId != null && savedId.isNotEmpty) ? savedId : null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading Remember Me: $e');
      return null;
    }
  }

  // Clear remembered ID/email for a specific role
  static Future<void> clearRememberedEmail(String role) async {
    String boolKey, idKey, passwordKey;
    switch (role) {
      case 'student':
        boolKey = StorageKeys.rememberMeStudent;
        idKey = StorageKeys.rememberedIdStudent;
        passwordKey = StorageKeys.rememberedPasswordStudent;
        break;
      case 'faculty':
        boolKey = StorageKeys.rememberMeFaculty;
        idKey = StorageKeys.rememberedIdFaculty;
        passwordKey = StorageKeys.rememberedPasswordFaculty;
        break;
      case 'teacher_assistant':
        boolKey = StorageKeys.rememberMeTA;
        idKey = StorageKeys.rememberedIdTA;
        passwordKey = StorageKeys.rememberedPasswordTA;
        break;
      default:
        return;
    }
    try {
      await SecureStorageService.remove(boolKey);
      await SecureStorageService.remove(idKey);
      await _secureStorage.delete(key: passwordKey);
      if (kDebugMode) debugPrint('✅ Remembered ID/email cleared for role: $role');
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error clearing Remember Me: $e');
    }
  }

  // Check if remember me is enabled for a specific role
  static Future<bool> isRememberMeEnabled(String role) async {
    switch (role) {
      case 'student':
        return (await SecureStorageService.getBool(StorageKeys.rememberMeStudent)) ?? false;
      case 'faculty':
        return (await SecureStorageService.getBool(StorageKeys.rememberMeFaculty)) ?? false;
      case 'teacher_assistant':
        return (await SecureStorageService.getBool(StorageKeys.rememberMeTA)) ?? false;
      default:
        return false;
    }
  }

  // ============== OFFLINE LOGIN FUNCTIONALITY ==============

  // Save offline credentials securely
  static Future<void> saveOfflineCredentials({
    required String userId,
    required String password,
    required String email,
    required String userName,
    required String role,
  }) async {
    try {
      String passwordKey, userIdKey, emailKey, nameKey;

      switch (role) {
        case 'student':
          passwordKey = StorageKeys.offlinePasswordStudent;
          userIdKey = StorageKeys.offlineUserIdStudent;
          emailKey = StorageKeys.offlineEmailStudent;
          nameKey = StorageKeys.offlineNameStudent;
          break;
        case 'faculty':
          passwordKey = StorageKeys.offlinePasswordFaculty;
          userIdKey = StorageKeys.offlineUserIdFaculty;
          emailKey = StorageKeys.offlineEmailFaculty;
          nameKey = StorageKeys.offlineNameFaculty;
          break;
        case 'teacher_assistant':
          passwordKey = StorageKeys.offlinePasswordTA;
          userIdKey = StorageKeys.offlineUserIdTA;
          emailKey = StorageKeys.offlineEmailTA;
          nameKey = StorageKeys.offlineNameTA;
          break;
        default:
          return;
      }

      final passwordHash = BCrypt.hashpw(password, BCrypt.gensalt(logRounds: 10));
      await _secureStorage.write(key: passwordKey, value: passwordHash);
      await _secureStorage.write(key: userIdKey, value: userId);
      await _secureStorage.write(key: emailKey, value: email);
      await _secureStorage.write(key: nameKey, value: userName);

      if (kDebugMode) {
        debugPrint(
          '✅ Offline credentials saved for $role: ${SecurityGuard.redact(userId)}',
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error saving offline credentials: $e');
    }
  }

  // Get saved password for offline login
  static Future<String?> getOfflinePassword(String role) async {
    try {
      String passwordKey;

      switch (role) {
        case 'student':
          passwordKey = StorageKeys.offlinePasswordStudent;
          break;
        case 'faculty':
          passwordKey = StorageKeys.offlinePasswordFaculty;
          break;
        case 'teacher_assistant':
          passwordKey = StorageKeys.offlinePasswordTA;
          break;
        default:
          return null;
      }

      return await _secureStorage.read(key: passwordKey);
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error reading offline password: $e');
      return null;
    }
  }

  // Get all offline credentials for a role
  static Future<Map<String, String?>> getOfflineCredentials(String role) async {
    try {
      String passwordKey, userIdKey, emailKey, nameKey;

      switch (role) {
        case 'student':
          passwordKey = StorageKeys.offlinePasswordStudent;
          userIdKey = StorageKeys.offlineUserIdStudent;
          emailKey = StorageKeys.offlineEmailStudent;
          nameKey = StorageKeys.offlineNameStudent;
          break;
        case 'faculty':
          passwordKey = StorageKeys.offlinePasswordFaculty;
          userIdKey = StorageKeys.offlineUserIdFaculty;
          emailKey = StorageKeys.offlineEmailFaculty;
          nameKey = StorageKeys.offlineNameFaculty;
          break;
        case 'teacher_assistant':
          passwordKey = StorageKeys.offlinePasswordTA;
          userIdKey = StorageKeys.offlineUserIdTA;
          emailKey = StorageKeys.offlineEmailTA;
          nameKey = StorageKeys.offlineNameTA;
          break;
        default:
          return {};
      }

      final passwordHash = await _secureStorage.read(key: passwordKey);
      final userId = await _secureStorage.read(key: userIdKey);
      final email = await _secureStorage.read(key: emailKey);
      final userName = await _secureStorage.read(key: nameKey);

      return {
        'password': null,
        'passwordHash': passwordHash,
        'userId': userId,
        'email': email,
        'userName': userName,
      };
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error reading offline credentials: $e');
      return {};
    }
  }

  // Verify offline credentials
  static Future<bool> verifyOfflineCredentials({
    required String userId,
    required String password,
    required String role,
  }) async {
    try {
      final savedCreds = await getOfflineCredentials(role);
      final savedPasswordHash = savedCreds['passwordHash'];
      final savedUserId = savedCreds['userId'];

      if (savedPasswordHash == null || savedUserId == null) {
        return false;
      }

      // Normalize to digits (and optional leading-zero strip) so CMP-0100992-F2024, 0100992, 100992 match.
      String digitsOnly(String v) {
        final digits = v.replaceAll(RegExp(r'\D'), '');
        return digits.isEmpty ? v : digits;
      }
      String normalizedNumeric(String v) {
        final d = digitsOnly(v);
        if (d.isEmpty) return v;
        final noLeading = d.replaceFirst(RegExp(r'^0+'), '');
        return noLeading.isEmpty ? '0' : noLeading;
      }

      final savedEmail = savedCreds['email'];
      bool inputMatchesId;

      // For students, IDs can be stored as full code (CMP-0100992-F2024) or numeric; allow email too.
      if (role == 'student') {
        final inputNorm = normalizedNumeric(userId);
        final savedNorm = normalizedNumeric(savedUserId);
        inputMatchesId = inputNorm.isNotEmpty && inputNorm == savedNorm;
        if (!inputMatchesId && userId.trim().toLowerCase() == savedUserId.trim().toLowerCase()) {
          inputMatchesId = true;
        }
      } else if (RegExp(r'\d').hasMatch(userId) && RegExp(r'\d').hasMatch(savedUserId)) {
        inputMatchesId = normalizedNumeric(userId) == normalizedNumeric(savedUserId);
      } else {
        inputMatchesId = userId.trim() == savedUserId.trim();
      }

      final inputMatchesEmail = savedEmail != null && savedEmail.isNotEmpty &&
          userId.trim().toLowerCase() == savedEmail.trim().toLowerCase();

      final passwordMatches = _verifyBcrypt(savedPasswordHash, password);
      if ((inputMatchesId || inputMatchesEmail) && passwordMatches) {
        if (kDebugMode) debugPrint('✅ Offline credentials verified for $role');
        return true;
      }

      return false;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error verifying offline credentials: $e');
      return false;
    }
  }

  // Clear offline credentials for a role
  static Future<void> clearOfflineCredentials(String role) async {
    try {
      String passwordKey, userIdKey, emailKey, nameKey;

      switch (role) {
        case 'student':
          passwordKey = StorageKeys.offlinePasswordStudent;
          userIdKey = StorageKeys.offlineUserIdStudent;
          emailKey = StorageKeys.offlineEmailStudent;
          nameKey = StorageKeys.offlineNameStudent;
          break;
        case 'faculty':
          passwordKey = StorageKeys.offlinePasswordFaculty;
          userIdKey = StorageKeys.offlineUserIdFaculty;
          emailKey = StorageKeys.offlineEmailFaculty;
          nameKey = StorageKeys.offlineNameFaculty;
          break;
        case 'teacher_assistant':
          passwordKey = StorageKeys.offlinePasswordTA;
          userIdKey = StorageKeys.offlineUserIdTA;
          emailKey = StorageKeys.offlineEmailTA;
          nameKey = StorageKeys.offlineNameTA;
          break;
        default:
          return;
      }

      await _secureStorage.delete(key: passwordKey);
      await _secureStorage.delete(key: userIdKey);
      await _secureStorage.delete(key: emailKey);
      await _secureStorage.delete(key: nameKey);

      if (kDebugMode) debugPrint('✅ Offline credentials cleared for $role');
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error clearing offline credentials: $e');
    }
  }

  // Check if offline credentials exist for a role
  static Future<bool> hasOfflineCredentials(String role) async {
    try {
      final creds = await getOfflineCredentials(role);
      return creds['passwordHash'] != null &&
          creds['userId'] != null &&
          creds['email'] != null;
    } catch (e) {
      return false;
    }
  }

  static bool _verifyBcrypt(String storedHash, String password) {
    try {
      final isBcrypt = storedHash.startsWith(r'$2a$') ||
          storedHash.startsWith(r'$2b$') ||
          storedHash.startsWith(r'$2y$');
      if (!isBcrypt) return false;
      return BCrypt.checkpw(password, storedHash);
    } catch (_) {
      return false;
    }
  }
}