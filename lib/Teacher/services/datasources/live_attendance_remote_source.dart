import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/lecture_attendance.dart';

class LiveAttendanceRemoteDataSource {
  final supabase = Supabase.instance.client;

  /// Detect whether [instanceId] lives in lectureinstance or sectioninstance,
  /// and fetch the corresponding attendance rows.
  ///
  /// IMPORTANT: In offline mode the calling cubit is [OfflineLiveAttendanceCubit]
  /// which never reaches this class.  This source is only used by
  /// [LiveAttendanceCubit] (online mode).  Nevertheless, the legacy detection
  /// logic queried lectureinstance / sectioninstance by their *instance* IDs,
  /// which broke for offering-style IDs (e.g. IS351-2025-FALL-G1-OFR-…).
  ///
  /// The fix: try to detect the table from the ID suffix before hitting the DB.
  Future<List<LectureAttendanceModel>> getAttendanceForLecture(
      String instanceId) async {
    try {
      if (kDebugMode) {
        debugPrint('📡 ========================================');
        debugPrint('📡 Fetching attendance for instance: $instanceId');
        debugPrint('📡 ========================================');
      }

      String? tableName;
      String? instanceColumn;

      // ── Fast-path: detect table from well-known ID patterns ────────────────
      // Lecture instances typically start with 'L', section instances with 'S'.
      // If neither matches we fall through to the DB-probe logic below.
      final upper = instanceId.toUpperCase();
      if (upper.startsWith('L')) {
        tableName = 'lectureattendance';
        instanceColumn = 'linstanceid';
        if (kDebugMode) {
          debugPrint('🔎 Fast-path → lectureattendance (ID starts with L)');
        }
      } else if (upper.startsWith('S')) {
        tableName = 'sectionattendance';
        instanceColumn = 'sinstanceid';
        if (kDebugMode) {
          debugPrint('🔎 Fast-path → sectionattendance (ID starts with S)');
        }
      }

      // ── Fallback: probe both instance tables ──────────────────────────────
      if (tableName == null) {
        if (kDebugMode) {
          debugPrint('🔎 No prefix match — probing lectureinstance …');
        }
        try {
          final lectureCheck = await supabase
              .from('lectureinstance')
              .select('linstanceid')
              .eq('linstanceid', instanceId)
              .maybeSingle();

          if (lectureCheck != null) {
            tableName = 'lectureattendance';
            instanceColumn = 'linstanceid';
            if (kDebugMode) {
              debugPrint('✅ Found in lectureinstance → lectureattendance');
            }
          }
        } catch (e) {
          if (kDebugMode) debugPrint('⚠️ Probe lectureinstance failed: $e');
        }
      }

      if (tableName == null) {
        if (kDebugMode) {
          debugPrint('🔎 Probing sectioninstance …');
        }
        try {
          final sectionCheck = await supabase
              .from('sectioninstance')
              .select('sinstanceid')
              .eq('sinstanceid', instanceId)
              .maybeSingle();

          if (sectionCheck != null) {
            tableName = 'sectionattendance';
            instanceColumn = 'sinstanceid';
            if (kDebugMode) {
              debugPrint('✅ Found in sectioninstance → sectionattendance');
            }
          }
        } catch (e) {
          if (kDebugMode) debugPrint('⚠️ Probe sectioninstance failed: $e');
        }
      }

      // ── Also probe the offering tables as a last resort ───────────────────
      // Some IDs are offering IDs passed directly (online shortcut).
      if (tableName == null) {
        if (kDebugMode) {
          debugPrint('🔎 Probing lecturecourseoffering …');
        }
        try {
          final offeringCheck = await supabase
              .from('lecturecourseoffering')
              .select('lectureofferingid')
              .eq('lectureofferingid', instanceId)
              .maybeSingle();

          if (offeringCheck != null) {
            // Fetch all instances for this offering and union their attendance
            return await _fetchByOfferingId(
              instanceId,
              'lectureinstance',
              'linstanceid',
              'lectureattendance',
              'lectureofferingid',
            );
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('⚠️ Probe lecturecourseoffering failed: $e');
          }
        }
      }

      if (tableName == null) {
        if (kDebugMode) {
          debugPrint('🔎 Probing sectioncourseoffering …');
        }
        try {
          final offeringCheck = await supabase
              .from('sectioncourseoffering')
              .select('sectionofferingid')
              .eq('sectionofferingid', instanceId)
              .maybeSingle();

          if (offeringCheck != null) {
            return await _fetchByOfferingId(
              instanceId,
              'sectioninstance',
              'sinstanceid',
              'sectionattendance',
              'sectionofferingid',
            );
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('⚠️ Probe sectioncourseoffering failed: $e');
          }
        }
      }

      // ── Nothing matched ───────────────────────────────────────────────────
      if (tableName == null || instanceColumn == null) {
        if (kDebugMode) {
          debugPrint(
            '❌ Instance ID not found in any table: $instanceId\n'
                '❌ Make sure the instance exists before starting attendance.',
          );
        }
        return [];
      }

      if (kDebugMode) {
        debugPrint('📘 Query: table=$tableName  column=$instanceColumn  id=$instanceId');
      }

      // ── Main attendance fetch ─────────────────────────────────────────────
      return await _fetchAttendance(tableName, instanceColumn, instanceId);
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ ========================================');
        debugPrint('❌ Error fetching attendance: $e');
        debugPrint('❌ Stack trace: $stackTrace');
        debugPrint('❌ ========================================');
      }
      rethrow;
    }
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  /// Fetch attendance rows for a known [tableName] / [instanceColumn] / [instanceId].
  Future<List<LectureAttendanceModel>> _fetchAttendance(
      String tableName,
      String instanceColumn,
      String instanceId,
      ) async {
    final response = await supabase
        .from(tableName)
        .select('''
          $instanceColumn,
          studentid,
          scannedat,
          ispresent,
          student:studentid (
            fullname,
            email,
            studentid
          )
        ''')
        .eq(instanceColumn, instanceId)
        .order('scannedat', ascending: false);

    if (kDebugMode) {
      debugPrint('📦 Raw response type: ${response.runtimeType}');
    }

    final list = response as List<dynamic>;
    if (kDebugMode) {
      debugPrint('📦 Number of records fetched: ${list.length}');
    }

    if (list.isEmpty && kDebugMode) {
      debugPrint('⚠️ No attendance records found yet. Waiting for students to scan…');
    }

    final models = list.map((json) {
      if (kDebugMode) debugPrint('🔄 Processing record: $json');

      final student = json['student'];
      if (kDebugMode) debugPrint('   Student data: $student');

      final model = LectureAttendanceModel.fromJson({
        'AttendanceId': '${json[instanceColumn]}_${json["studentid"]}',
        'StudentId': json['studentid'] ?? '',
        'InstanceId': instanceId,
        'ScanTime': json['scannedat'] ?? DateTime.now().toIso8601String(),
        'Status': json['ispresent'] == true ? 'Present' : 'Absent',
        'Student': {
          'FullName': student?['fullname'] ?? 'Unknown',
          'StudentCode': student?['studentid'] ?? '',
        },
      });

      if (kDebugMode) {
        debugPrint('   ✅ Created model: ${model.studentName} (${model.studentCode})');
      }
      return model;
    }).toList();

    if (kDebugMode) {
      debugPrint('✅ Successfully processed ${models.length} attendance records');
      debugPrint('📡 ========================================');
    }

    return models;
  }

  /// When the ID is an *offering* ID, find the most-recent instance for it
  /// and return that instance's attendance.  Useful as a last-resort for
  /// online sessions where the caller passes an offeringId instead of an
  /// instanceId.
  Future<List<LectureAttendanceModel>> _fetchByOfferingId(
      String offeringId,
      String instanceTable,
      String instanceIdColumn,
      String attendanceTable,
      String offeringFkColumn,
      ) async {
    if (kDebugMode) {
      debugPrint(
        '🔎 Fetching attendance via offeringId=$offeringId '
            '(instanceTable=$instanceTable)',
      );
    }

    // Find the most recent instance for this offering
    final instanceRows = await supabase
        .from(instanceTable)
        .select(instanceIdColumn)
        .eq(offeringFkColumn, offeringId)
        .order('meetingdate', ascending: false)
        .limit(1);

    final instances = instanceRows as List<dynamic>;
    if (instances.isEmpty) {
      if (kDebugMode) {
        debugPrint('⚠️ No instances found for offering: $offeringId');
      }
      return [];
    }

    final latestInstanceId = instances.first[instanceIdColumn] as String;
    if (kDebugMode) {
      debugPrint('✅ Latest instance for offering: $latestInstanceId');
    }

    return await _fetchAttendance(
      attendanceTable,
      instanceIdColumn,
      latestInstanceId,
    );
  }
}