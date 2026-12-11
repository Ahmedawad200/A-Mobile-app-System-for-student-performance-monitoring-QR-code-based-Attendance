import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../services/app_storage_service.dart';
import '../../services/storage_keys.dart';

/// Shared offline cache for Teacher screens (courses, sessions, statistics, students, attendance).
///
/// **Where is the data cached?**
/// Data is stored on the device using [AppStorageService] (SharedPreferences).
/// Keys are defined in [StorageKeys]: teacherCourses, teacherSessions, teacherStats,
/// teacherStudents, teacherAllStudents, teacherAttendanceHistory (per faculty/offering ID).
class TeacherOfflineCache {
  // ─────────────────────────────────────────────────────────────────────────────
  // COURSES
  // ─────────────────────────────────────────────────────────────────────────────

  static Future<void> cacheCourses(
      String facultyId, List<Map<String, dynamic>> courses) async {
    try {
      final ok = await AppStorageService.setString(
        StorageKeys.teacherCourses(facultyId),
        jsonEncode(courses),
      );
      if (ok && kDebugMode) {
        debugPrint('✅ Cached ${courses.length} courses for offline');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error caching courses: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getCachedCourses(
      String facultyId) async {
    try {
      final s = await AppStorageService.getString(
          StorageKeys.teacherCourses(facultyId));
      if (s == null || s.isEmpty) return [];
      final list = jsonDecode(s) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading cached courses: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // SESSIONS
  // ─────────────────────────────────────────────────────────────────────────────

  static Future<void> cacheSessions(
      String facultyId, List<Map<String, dynamic>> sessions) async {
    try {
      final ok = await AppStorageService.setString(
        StorageKeys.teacherSessions(facultyId),
        jsonEncode(sessions),
      );
      if (ok && kDebugMode) {
        debugPrint('✅ Cached ${sessions.length} sessions for offline');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error caching sessions: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getCachedSessions(
      String facultyId) async {
    try {
      final s = await AppStorageService.getString(
          StorageKeys.teacherSessions(facultyId));
      if (s == null || s.isEmpty) return [];
      final list = jsonDecode(s) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading cached sessions: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STATISTICS SUMMARY
  // ─────────────────────────────────────────────────────────────────────────────

  /// Cache the high-level statistics summary (KPI cards + course list) for offline.
  static Future<void> cacheStatisticsSummary(
      String facultyId,
      Map<String, dynamic> summary,
      List<Map<String, dynamic>> courses,
      ) async {
    try {
      final ok = await AppStorageService.setString(
        StorageKeys.teacherStats(facultyId),
        jsonEncode({'summary': summary, 'courses': courses}),
      );
      if (ok && kDebugMode) {
        debugPrint('✅ Cached statistics summary for offline');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error caching statistics: $e');
    }
  }

  /// Retrieve the cached statistics summary. Returns null if not found.
  static Future<Map<String, dynamic>?> getCachedStatisticsSummary(
      String facultyId) async {
    try {
      final s = await AppStorageService.getString(
          StorageKeys.teacherStats(facultyId));
      if (s == null || s.isEmpty) return null;
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading cached statistics: $e');
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STATISTICS COURSE DETAILS
  // ─────────────────────────────────────────────────────────────────────────────

  /// Cache per-course statistics details for offline use.
  ///
  /// Stores: weekly attendance, attendance heatmap, grade distribution,
  /// average scores, and at-risk students — all keyed by facultyId + offeringId.
  static Future<void> cacheStatisticsCourseDetails(
      String facultyId,
      String offeringId, {
        required List<Map<String, dynamic>> weeklyAttendance,
        required List<Map<String, dynamic>> attendanceHeatmap,
        required Map<String, int> gradeDistribution,
        required Map<String, double> averageScores,
        required List<Map<String, dynamic>> atRiskStudents,
      }) async {
    try {
      // Explicitly convert typed maps to plain Map<String, dynamic> to guarantee
      // clean JSON serialization without type mismatch issues.
      final payload = <String, dynamic>{
        'weeklyAttendance': weeklyAttendance,
        'attendanceHeatmap': attendanceHeatmap,
        'gradeDistribution':
        gradeDistribution.map((k, v) => MapEntry(k, v)),
        'averageScores': averageScores.map((k, v) => MapEntry(k, v)),
        'atRiskStudents': atRiskStudents,
      };
      final ok = await AppStorageService.setString(
        StorageKeys.teacherStatsCourse(facultyId, offeringId),
        jsonEncode(payload),
      );
      if (ok && kDebugMode) {
        debugPrint('✅ Cached statistics course details for $offeringId offline');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error caching statistics course details: $e');
      }
    }
  }

  /// Retrieve cached per-course statistics details.
  ///
  /// Returns null when no cache entry exists or on parse failure.
  static Future<Map<String, dynamic>?> getCachedStatisticsCourseDetails(
      String facultyId,
      String offeringId,
      ) async {
    try {
      final s = await AppStorageService.getString(
        StorageKeys.teacherStatsCourse(facultyId, offeringId),
      );
      if (s == null || s.isEmpty) return null;
      final decoded = jsonDecode(s);
      if (decoded is! Map<String, dynamic>) return null;
      return decoded;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error loading cached statistics course details: $e');
      }
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STUDENTS (per offering)
  // ─────────────────────────────────────────────────────────────────────────────

  static Future<void> cacheStudents(
      String offeringId, List<Map<String, dynamic>> students) async {
    try {
      final ok = await AppStorageService.setString(
        StorageKeys.teacherStudents(offeringId),
        jsonEncode(students),
      );
      if (ok && kDebugMode) {
        debugPrint('✅ Cached ${students.length} students for offline');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error caching students: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getCachedStudents(
      String offeringId) async {
    try {
      final s = await AppStorageService.getString(
          StorageKeys.teacherStudents(offeringId));
      if (s == null || s.isEmpty) return [];
      final list = jsonDecode(s) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading cached students: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ALL STUDENTS (Students List screen, per faculty)
  // ─────────────────────────────────────────────────────────────────────────────

  /// Cache the full student list (for the Students List screen) per faculty.
  static Future<void> cacheAllStudents(
      String facultyId, List<Map<String, dynamic>> students) async {
    try {
      final ok = await AppStorageService.setString(
        StorageKeys.teacherAllStudents(facultyId),
        jsonEncode(students),
      );
      if (ok && kDebugMode) {
        debugPrint(
            '✅ Cached ${students.length} students list for offline');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error caching students list: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getCachedAllStudents(
      String facultyId) async {
    try {
      final s = await AppStorageService.getString(
          StorageKeys.teacherAllStudents(facultyId));
      if (s == null || s.isEmpty) return [];
      final list = jsonDecode(s) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading cached students list: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ATTENDANCE HISTORY (per faculty)
  // ─────────────────────────────────────────────────────────────────────────────

  /// Cache attendance history (for the Attendance History screen) per faculty.
  static Future<void> cacheAttendanceHistory(
      String facultyId, List<Map<String, dynamic>> records) async {
    try {
      final ok = await AppStorageService.setString(
        StorageKeys.teacherAttendanceHistory(facultyId),
        jsonEncode(records),
      );
      if (ok && kDebugMode) {
        debugPrint(
            '✅ Cached ${records.length} attendance history for offline');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error caching attendance history: $e');
    }
  }

  static Future<List<Map<String, dynamic>>> getCachedAttendanceHistory(
      String facultyId) async {
    try {
      final s = await AppStorageService.getString(
          StorageKeys.teacherAttendanceHistory(facultyId));
      if (s == null || s.isEmpty) return [];
      final list = jsonDecode(s) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error loading cached attendance history: $e');
      }
      return [];
    }
  }
}