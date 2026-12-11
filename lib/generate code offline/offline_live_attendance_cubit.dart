import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qra/Teacher/models/lecture_attendance.dart';

import '../Teacher/viewmodels/live_attendance/live_attendance_state.dart';
import 'offline_session_service.dart';

class OfflineLiveAttendanceCubit extends Cubit<LiveAttendanceState> {
  final OfflineSessionService _offlineService = OfflineSessionService();
  Timer? _pollTimer;
  String? _currentSessionId;

  /// How many times we have tried to find the session before giving up.
  int _sessionWaitRetries = 0;
  static const int _maxSessionWaitRetries = 10;
  static const Duration _sessionWaitDelay = Duration(milliseconds: 400);

  OfflineLiveAttendanceCubit() : super(LiveAttendanceInitial());

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Start polling for offline attendance updates.
  ///
  /// Includes a retry-with-backoff guard to avoid a race condition where
  /// polling begins before [OfflineSessionService.createOfflineSession] has
  /// finished writing to the local database.
  void startOfflinePolling(String sessionId, {int intervalSeconds = 2}) {
    if (kDebugMode) {
      debugPrint('📡 Starting offline polling for session: $sessionId');
    }

    _currentSessionId = sessionId;
    _sessionWaitRetries = 0;

    // Wait until the session actually exists before polling starts, then
    // kick off the periodic timer.
    _waitForSessionThenPoll(sessionId, intervalSeconds: intervalSeconds);
  }

  /// Fetch offline attendance from local database.
  Future<void> fetchOfflineAttendance(String sessionId) async {
    try {
      if (kDebugMode) {
        debugPrint('🔄 Fetching offline attendance for session: $sessionId');
      }

      final sessionExists = await _offlineService.sessionExists(sessionId);
      if (!sessionExists) {
        if (kDebugMode) {
          debugPrint('⚠️ Session not found in local database: $sessionId');
        }
        emit(LiveAttendanceLoaded([]));
        return;
      }

      // rethrow is enabled in the updated OfflineSessionService, so errors
      // bubble up here and we emit a proper error state.
      final attendanceList =
      await _offlineService.getSessionAttendance(sessionId);

      final list = attendanceList.map((record) {
        return LectureAttendance(
          attendanceId: '',
          studentId: record['studentId'] as String,
          instanceId: sessionId,
          scanTime: record['scanTime'] as DateTime,
          status: record['status'] as String? ?? 'Present',
          studentName: record['studentName'] as String?,
          studentCode: record['studentCode'] as String?,
        );
      }).toList();

      if (kDebugMode) {
        debugPrint('✅ Loaded ${list.length} offline attendance records');
      }

      emit(LiveAttendanceLoaded(list));
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Error fetching offline attendance: $e');
        debugPrint('📍 Stack trace: $stackTrace');
      }
      emit(LiveAttendanceError(
          'Failed to load offline attendance: ${e.toString()}'));
    }
  }

  /// Manually refresh attendance.
  void refreshAttendance() {
    if (_currentSessionId != null) {
      fetchOfflineAttendance(_currentSessionId!);
    }
  }

  /// Record a student attendance manually (offline).
  Future<bool> recordStudentAttendance({
    required String sessionId,
    required String studentId,
    String? studentName,
    String? studentCode,
  }) async {
    try {
      await _offlineService.recordAttendance(
        sessionId: sessionId,
        studentId: studentId,
        studentName: studentName,
        studentCode: studentCode,
      );
      await fetchOfflineAttendance(sessionId);
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Error recording offline attendance: $e');
      }
      return false;
    }
  }

  /// Stop polling.
  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _currentSessionId = null;
    _sessionWaitRetries = 0;
    if (kDebugMode) debugPrint('🛑 Stopped offline polling');
  }

  @override
  Future<void> close() {
    stopPolling();
    return super.close();
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  /// Waits (with bounded retries) until [sessionId] exists in the local DB,
  /// then performs the initial fetch and starts the periodic poll timer.
  ///
  /// This avoids the race condition where polling begins before
  /// [OfflineSessionService.createOfflineSession] commits.
  Future<void> _waitForSessionThenPoll(
      String sessionId, {
        required int intervalSeconds,
      }) async {
    while (_sessionWaitRetries < _maxSessionWaitRetries) {
      // Guard: if stopPolling() was called while we were waiting, abort.
      if (_currentSessionId != sessionId) return;

      final exists = await _offlineService.sessionExists(sessionId);
      if (exists) {
        if (kDebugMode) {
          debugPrint(
            '✅ Session found after $_sessionWaitRetries retries — '
                'starting poll for $sessionId',
          );
        }
        // Initial fetch now that the session exists.
        await fetchOfflineAttendance(sessionId);

        // Guard again after the await.
        if (_currentSessionId != sessionId) return;

        // Start the periodic timer.
        _pollTimer?.cancel();
        _pollTimer = Timer.periodic(
          Duration(seconds: intervalSeconds),
              (_) {
            if (_currentSessionId == sessionId) {
              fetchOfflineAttendance(sessionId);
            }
          },
        );
        return;
      }

      _sessionWaitRetries++;
      if (kDebugMode) {
        debugPrint(
          '⏳ Waiting for session to be created … '
              '(retry $_sessionWaitRetries/$_maxSessionWaitRetries)',
        );
      }
      await Future<void>.delayed(_sessionWaitDelay);
    }

    // Session never appeared — surface an error.
    if (kDebugMode) {
      debugPrint(
        '❌ Session $sessionId never found in local DB after '
            '$_maxSessionWaitRetries retries.',
      );
    }
    emit(const LiveAttendanceError(
      'Could not find the offline session. Please restart.',
    ));
  }
}

// ── AttendanceRecord model ─────────────────────────────────────────────────

class AttendanceRecord {
  final String studentId;
  final String? studentName;
  final String? studentCode;
  final DateTime scanTime;
  final String status;

  AttendanceRecord({
    required this.studentId,
    this.studentName,
    this.studentCode,
    required this.scanTime,
    required this.status,
  });

  Map<String, dynamic> toJson() {
    return {
      'studentId': studentId,
      'studentName': studentName,
      'studentCode': studentCode,
      'scanTime': scanTime.toIso8601String(),
      'status': status,
    };
  }

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceRecord(
      studentId: json['studentId'] as String,
      studentName: json['studentName'] as String?,
      studentCode: json['studentCode'] as String?,
      scanTime: DateTime.parse(json['scanTime'] as String),
      status: json['status'] as String? ?? 'Present',
    );
  }
}