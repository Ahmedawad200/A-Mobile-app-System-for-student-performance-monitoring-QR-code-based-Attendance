import 'dart:convert';

import '../services/secure_storage_service.dart';

class OfflineStorageService {
  static const String _pendingAttendanceKey = 'pending_attendance';
  static const String _attendanceHistoryPrefix = 'attendance_history_';

  Future<void> savePendingAttendance(String studentId, String instanceId) async {
    final pendingList = await getPendingAttendance();
    final alreadyQueued = pendingList.any(
      (entry) =>
          entry['studentId'] == studentId && entry['instanceId'] == instanceId,
    );
    if (alreadyQueued) return;

    final newEntry = {
      'studentId': studentId,
      'instanceId': instanceId,
      'timestamp': DateTime.now().toIso8601String(),
    };

    pendingList.add(newEntry);
    await SecureStorageService.setString(
      _pendingAttendanceKey,
      jsonEncode(pendingList),
    );
  }

  Future<List<Map<String, dynamic>>> getPendingAttendance() async {
    final jsonString =
    await SecureStorageService.getString(_pendingAttendanceKey);

    if (jsonString == null || jsonString.isEmpty) return [];

    final List<dynamic> decoded = jsonDecode(jsonString);
    return decoded.cast<Map<String, dynamic>>();
  }

  Future<void> removePendingAttendance(
      String studentId, String instanceId) async {
    final pendingList = await getPendingAttendance();

    pendingList.removeWhere((entry) =>
    entry['studentId'] == studentId && entry['instanceId'] == instanceId);

    await SecureStorageService.setString(
      _pendingAttendanceKey,
      jsonEncode(pendingList),
    );
  }

  Future<void> clearAllPending() async {
    await SecureStorageService.remove(_pendingAttendanceKey);
  }

  Future<int> getPendingCount() async {
    final pending = await getPendingAttendance();
    return pending.length;
  }

  /// Cache attendance history for offline viewing (encrypted).
  /// All keys use snake_case to match the repository's serialisation format.
  Future<void> cacheAttendanceHistory(
      String studentId,
      List<Map<String, dynamic>> records,
      ) async {
    // Normalise keys to snake_case before persisting so that
    // _attendanceFromCache in the repository can always read them reliably,
    // regardless of where the data came from.
    final normalised = records.map(_normaliseKeys).toList();
    await SecureStorageService.setString(
      '$_attendanceHistoryPrefix$studentId',
      jsonEncode(normalised),
    );
  }

  /// Get cached attendance history (for offline).
  Future<List<Map<String, dynamic>>> getCachedAttendanceHistory(
      String studentId,
      ) async {
    final jsonString = await SecureStorageService.getString(
        '$_attendanceHistoryPrefix$studentId');
    if (jsonString == null || jsonString.isEmpty) return [];
    try {
      final decoded = jsonDecode(jsonString) as List<dynamic>;
      // Normalise on read too so that any legacy camelCase entries are
      // transparently upgraded without requiring a cache wipe.
      return decoded
          .cast<Map<String, dynamic>>()
          .map(_normaliseKeys)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Converts camelCase attendance record keys → snake_case so both the
  /// repository cache writer (supabase_remote_data_source) and the
  /// screen-level cache writer (attendance_history_screen) produce records
  /// that _attendanceFromCache() can read without ambiguity.
  static Map<String, dynamic> _normaliseKeys(Map<String, dynamic> raw) {
    return {
      // identity fields — already consistent
      'studentid':  raw['studentid']  ?? raw['studentId']  ?? '',
      'instanceid': raw['instanceid'] ?? raw['instanceId'] ?? '',
      // time
      'scannedat':  raw['scannedat']  ?? raw['scanTime']   ?? '',
      // status — accept both bool (repo) and string (screen)
      'ispresent':  _toIsBool(raw['ispresent'] ?? raw['isPresent'] ??
          raw['status']    ?? raw['Status']),
      // type
      'type':       raw['type'] ?? 'lecture',
      // course info — the two differing conventions unified here
      'coursecode': raw['coursecode'] ?? raw['courseCode'] ?? '',
      'coursename': raw['coursename'] ?? raw['courseName'] ?? '',
    };
  }

  /// Converts whatever the `ispresent` slot holds into a bool.
  static bool _toIsBool(dynamic value) {
    if (value is bool) return value;
    if (value is String) {
      final lower = value.toLowerCase();
      return lower == 'true' || lower == 'present' || lower == '1';
    }
    if (value is int) return value != 0;
    return false;
  }
}