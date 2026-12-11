import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../generate code offline/offline_session_service.dart';
import '../../models/lecture_attendance.dart';

abstract class LiveAttendanceRepository {
  Future<List<LectureAttendance>> getAttendanceForLecture(String instanceId);
}




/// Syncs offline SQLite attendance records up to Supabase
/// when the device comes back online.
///
/// Call [syncAllPendingSessions] from your [ConnectivityService_] listener
/// whenever connectivity is restored.
class AttendanceSyncService {
  final supabase = Supabase.instance.client;
  final OfflineSessionService _offlineService = OfflineSessionService();

  /// Entry point: find every unsynced local session and push it to Supabase.
  Future<void> syncAllPendingSessions() async {
    try {
      final sessions = await _offlineService.getUnsyncedSessions();
      if (sessions.isEmpty) {
        if (kDebugMode) debugPrint('✅ No unsynced sessions to push.');
        return;
      }

      for (final session in sessions) {
        final sessionId = session['id'] as String;
        await _syncSession(sessionId, session);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ syncAllPendingSessions failed: $e');
    }
  }

  Future<void> _syncSession(
      String sessionId, Map<String, dynamic> sessionRow) async {
    try {
      if (kDebugMode) debugPrint('🔄 Syncing session: $sessionId');

      final records = await _offlineService.getUnsyncedAttendance(sessionId);
      if (records.isEmpty) {
        // Nothing to push — just mark session synced
        await _offlineService.syncSession(sessionId,
            uploadAttendance: (_, __) async {});
        return;
      }

      // The sessionId stored offline IS the offeringId.
      // Resolve it to the most-recent instanceId in Supabase.
      final resolved = await _resolveToInstanceId(sessionId);
      if (resolved == null) {
        if (kDebugMode) {
          debugPrint(
              '⚠️  Could not resolve offeringId=$sessionId to an instanceId. '
                  'Skipping — will retry next sync.');
        }
        return;
      }

      final instanceId = resolved['instanceId'] as String;
      final attendanceTable = resolved['attendanceTable'] as String;
      final instanceColumn = resolved['instanceColumn'] as String;

      if (kDebugMode) {
        debugPrint(
            '📍 Resolved $sessionId → instanceId=$instanceId  table=$attendanceTable');
      }

      // Build upsert rows — skip any student already recorded online.
      final rows = records.map((r) {
        return {
          instanceColumn: instanceId,
          'studentid': r['student_id'],
          'scannedat': (r['scan_time'] as String), // ISO-8601 string
          'ispresent': true,
        };
      }).toList();

      // Upsert so re-runs are idempotent.
      await supabase
          .from(attendanceTable)
          .upsert(rows, onConflict: '$instanceColumn,studentid');

      if (kDebugMode) {
        debugPrint(
            '✅ Upserted ${rows.length} records into $attendanceTable');
      }

      // Mark everything synced locally.
      await _offlineService.syncSession(
        sessionId,
        uploadAttendance: (_, __) async {}, // already done above
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('❌ _syncSession($sessionId) failed: $e\n$st');
      }
    }
  }

  /// Given an offeringId, find the most-recent instance and return:
  ///   { instanceId, attendanceTable, instanceColumn }
  ///
  /// Returns null if the offering doesn't exist in Supabase.
  Future<Map<String, String>?> _resolveToInstanceId(
      String offeringId) async {
    // Try lecture offering first
    try {
      final lectureRows = await supabase
          .from('lectureinstance')
          .select('linstanceid')
          .eq('lectureofferingid', offeringId)
          .order('meetingdate', ascending: false)
          .limit(1);

      if ((lectureRows as List).isNotEmpty) {
        return {
          'instanceId': lectureRows.first['linstanceid'] as String,
          'attendanceTable': 'lectureattendance',
          'instanceColumn': 'linstanceid',
        };
      }
    } catch (_) {}

    // Try section offering
    try {
      final sectionRows = await supabase
          .from('sectioninstance')
          .select('sinstanceid')
          .eq('sectionofferingid', offeringId)
          .order('meetingdate', ascending: false)
          .limit(1);

      if ((sectionRows as List).isNotEmpty) {
        return {
          'instanceId': sectionRows.first['sinstanceid'] as String,
          'attendanceTable': 'sectionattendance',
          'instanceColumn': 'sinstanceid',
        };
      }
    } catch (_) {}

    return null;
  }
}