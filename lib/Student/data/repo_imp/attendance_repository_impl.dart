import 'package:flutter/foundation.dart';

import '../../../helpers/supabase_remote_data_source.dart';
import '../../../helpers/Attendance.dart';
import '../../../offlline scan QR/OfflineStorageService.dart';
import '../../../offlline scan QR/ConnectivityService.dart';
import '../../domain/repo/attendance_repository.dart';

class AttendanceRepositoryImpl implements AttendanceRepository {
  final SupabaseRemoteDataSource remoteDataSource;
  final OfflineStorageService offlineStorage;
  final ConnectivityService_ connectivityService;

  AttendanceRepositoryImpl(
      this.remoteDataSource,
      this.offlineStorage,
      this.connectivityService,
      );

  @override
  Future<void> markAttendance(String studentId, String instanceId) async {
    if (kDebugMode) debugPrint('🔍 Repository: Checking connection...');
    final isConnected = await connectivityService.isConnected();

    if (isConnected) {
      try {
        await remoteDataSource.markAttendance(studentId, instanceId);
        if (kDebugMode) debugPrint('✅ Repository: Online mark successful');
      } catch (e) {
        String errorMessage = e.toString();
        if (errorMessage.startsWith('Exception: ')) {
          errorMessage = errorMessage.substring(11);
        }
        final lower = errorMessage.toLowerCase();

        final isBusinessLogicError = lower.contains('not enrolled') ||
            lower.contains('already marked') ||
            lower.contains('invalid qr') ||
            lower.contains('expired') ||
            lower.contains('instance not found') ||
            lower.contains('invalid qr signature');

        if (isBusinessLogicError) {
          throw Exception(errorMessage);
        } else {
          await offlineStorage.savePendingAttendance(studentId, instanceId);
          throw Exception(
              'offline-Network error. Attendance saved offline and will sync when online.');
        }
      }
    } else {
      await offlineStorage.savePendingAttendance(studentId, instanceId);
      throw Exception(
          'offline-No internet connection. Attendance saved and will sync automatically when online.');
    }
  }

  @override
  Future<List<Attendance>> getAttendanceForStudent(String studentId) async {
    final isConnected = await connectivityService.isConnected();
    if (isConnected) {
      try {
        final result =
        await remoteDataSource.getAttendanceForStudent(studentId);

        // Persist to the single canonical cache via OfflineStorageService.
        // Keys are normalised to snake_case inside cacheAttendanceHistory so
        // _attendanceFromCache() can always read them consistently.
        final cacheData = result.map((a) {
          return {
            'studentid': a.studentId,
            'instanceid': a.instanceId,
            'scannedat': a.scanTime.toUtc().toIso8601String(),
            // FIX: always store as bool true/false so _attendanceFromCache
            // reads it consistently regardless of storage backend.
            'ispresent': a.status == 'Present',
            'type': a.type == AttendanceType.section ? 'section' : 'lecture',
            'coursecode': a.courseCode,
            'coursename': a.courseName,
          };
        }).toList();

        await offlineStorage.cacheAttendanceHistory(studentId, cacheData);

        return result;
      } catch (e) {
        final cached =
        await offlineStorage.getCachedAttendanceHistory(studentId);
        if (cached.isNotEmpty) {
          return cached.map(_attendanceFromCache).toList();
        }
        rethrow;
      }
    } else {
      final cached =
      await offlineStorage.getCachedAttendanceHistory(studentId);
      return cached.map(_attendanceFromCache).toList();
    }
  }

  Attendance _attendanceFromCache(Map<String, dynamic> m) {
    // Keys are always snake_case here because OfflineStorageService normalises
    // them on both read and write.
    final typeStr = m['type']?.toString() ?? 'lecture';
    final type =
    typeStr == 'section' ? AttendanceType.section : AttendanceType.lecture;

    // FIX: SQLite and some storage backends serialize booleans as integers
    // (1 = true, 0 = false). Handle both bool and int/String representations
    // so cached absent records are not incorrectly shown as present.
    final isPresent = _parseBool(m['ispresent']);

    return Attendance(
      studentId: m['studentid']?.toString() ?? '',
      instanceId: m['instanceid']?.toString() ?? '',
      scanTime: m['scannedat'] != null
          ? DateTime.parse(m['scannedat'] as String).toLocal()
          : DateTime.now(),
      status: isPresent ? 'Present' : 'Absent',
      type: type,
      courseCode: m['coursecode']?.toString() ?? '',
      courseName: m['coursename']?.toString() ?? '',
    );
  }

  /// Safely converts bool / int / String representations of a boolean value.
  /// SQLite stores booleans as 0/1 integers; shared_preferences may store
  /// them as the string "true"/"false". This handles all three cases.
  bool _parseBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final lower = value.toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return false;
  }

  @override
  Future<List<Attendance>> getAttendanceForLecture(String instanceId) async {
    return remoteDataSource.getAttendanceForLecture(instanceId);
  }

  @override
  Future<Map<String, dynamic>> syncPendingAttendance() async {
    final pendingList = await offlineStorage.getPendingAttendance();

    if (pendingList.isEmpty) {
      return {'synced': 0, 'failed': 0, 'errors': []};
    }

    int syncedCount = 0;
    int failedCount = 0;
    final List<String> errors = [];

    for (final entry in pendingList) {
      try {
        await remoteDataSource.markAttendance(
          entry['studentId'] as String,
          entry['instanceId'] as String,
        );

        await offlineStorage.removePendingAttendance(
          entry['studentId'] as String,
          entry['instanceId'] as String,
        );
        syncedCount++;
      } catch (e) {
        String errorMessage = e.toString();
        if (errorMessage.startsWith('Exception: ')) {
          errorMessage = errorMessage.substring(11);
        }
        final lower = errorMessage.toLowerCase();

        final isBusinessLogicError = lower.contains('already marked') ||
            lower.contains('not enrolled') ||
            lower.contains('invalid qr') ||
            lower.contains('expired') ||
            lower.contains('instance not found') ||
            lower.contains('invalid qr signature');

        if (isBusinessLogicError) {
          await offlineStorage.removePendingAttendance(
            entry['studentId'] as String,
            entry['instanceId'] as String,
          );
          errors.add(
              '${entry['instanceId']}: $errorMessage (removed from queue)');
        } else {
          failedCount++;
          errors.add('${entry['instanceId']}: $errorMessage');
        }
      }
    }

    return {'synced': syncedCount, 'failed': failedCount, 'errors': errors};
  }

  @override
  Future<int> getPendingAttendanceCount() async {
    return offlineStorage.getPendingCount();
  }

  @override
  Future<List<Map<String, dynamic>>> getPendingAttendanceList() async {
    return offlineStorage.getPendingAttendance();
  }
}