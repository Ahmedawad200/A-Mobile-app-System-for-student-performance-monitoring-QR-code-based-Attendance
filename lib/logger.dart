import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SystemLogger {
  static final SupabaseClient _supabase = Supabase.instance.client;

  /// Log a user login event
  static Future<bool> logLogin({
    required String userId,
    required String userType, // 'student', 'faculty', 'ta'
    required String userName,
  }) async {
    try {
      await _supabase.from('system_log').insert({
        'log_time': DateTime.now().toIso8601String(),
        'event_type': 'authentication',
        'action': 'login',
        'severity': 'info',
        'entity_type': userType,
        'entity_id': userId,
        'actor_type': userType,
        'actor_id': userId,
        'description': 'Login successful',
        'details': {
          'user_id': userId,
          'timestamp': DateTime.now().toIso8601String(),
        }
      });

      if (kDebugMode) debugPrint('✅ Login logged to system_log');
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Failed to log login: $e');
      return false;
    }
  }

  /// Log a user logout event
  static Future<bool> logLogout({
    required String userId,
    required String userType,
    required String userName,
  }) async {
    try {
      await _supabase.from('system_log').insert({
        'log_time': DateTime.now().toIso8601String(),
        'event_type': 'authentication',
        'action': 'logout',
        'severity': 'info',
        'entity_type': userType,
        'entity_id': userId,
        'actor_type': userType,
        'actor_id': userId,
        'description': 'Logout successful',
        'details': {
          'user_id': userId,
          'timestamp': DateTime.now().toIso8601String(),
        }
      });

      if (kDebugMode) debugPrint('✅ Logout logged to system_log');
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Failed to log logout: $e');
      return false;
    }
  }

  /// Log failed login attempt
  static Future<bool> logFailedLogin({
    required String userId,
    required String userType,
    String? reason,
  }) async {
    try {
      await _supabase.from('system_log').insert({
        'log_time': DateTime.now().toIso8601String(),
        'event_type': 'authentication',
        'action': 'login_failed',
        'severity': 'warning',
        'entity_type': userType,
        'entity_id': userId,
        'actor_type': userType,
        'actor_id': userId,
        'description': 'Failed login attempt',
        'details': {
          'user_id': userId,
          'reason': reason ?? 'Invalid credentials',
          'timestamp': DateTime.now().toIso8601String(),
        }
      });

      if (kDebugMode) debugPrint('⚠️ Failed login logged');
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Failed to log failed login: $e');
      return false;
    }
  }

  /// Log attendance marking
  static Future<bool> logAttendance({
    required String studentId,
    required String courseCode,
    required String action, // 'present', 'absent'
  }) async {
    try {
      await _supabase.from('system_log').insert({
        'log_time': DateTime.now().toIso8601String(),
        'event_type': 'attendance',
        'action': action,
        'severity': 'info',
        'entity_type': 'student',
        'entity_id': studentId,
        'actor_type': 'system',
        'description': 'Attendance marked',
        'details': {
          'student_id': studentId,
          'course_code': courseCode,
          'status': action,
          'timestamp': DateTime.now().toIso8601String(),
        }
      });
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Failed to log attendance: $e');
      return false;
    }
  }

  /// Log any custom event
  static Future<bool> logEvent({
    required String eventType,
    required String action,
    required String description,
    String severity = 'info',
    String? entityType,
    String? entityId,
    String? actorType,
    String? actorId,
    Map<String, dynamic>? details,
  }) async {
    try {
      await _supabase.from('system_log').insert({
        'log_time': DateTime.now().toIso8601String(),
        'event_type': eventType,
        'action': action,
        'severity': severity,
        'entity_type': entityType,
        'entity_id': entityId,
        'actor_type': actorType ?? 'system',
        'actor_id': actorId,
        'description': description,
        'details': details ?? {},
      });
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Failed to log event: $e');
      return false;
    }
  }
}
