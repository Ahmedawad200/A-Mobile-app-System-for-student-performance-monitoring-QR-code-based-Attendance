// helpers/supabase_remote_data_source.dart
// Fix summary vs previous version:
//  • sectionenrollment join now uses explicit FK hint
//    `sectioncourseoffering!sectionenrollment_sectionofferingid_fkey`
//    to avoid PostgREST ambiguity from the duplicate FK on sectioninstance.
//  • All other methods unchanged.

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../Keys constants.dart';
import '../Student/data/StudentModel.dart';
import '../Student/data/models/StudentDashboard.dart';
import 'Attendance.dart';
import 'attendance_model.dart';
import 'grade_letter_scale.dart';
import 'package:qra/ustils/supabase_manager.dart';

class SupabaseRemoteDataSource {
  final supabase = SupabaseManager.client;

  // ── Mark attendance ────────────────────────────────────────────────────────

  Future<void> markAttendance(String studentId, String instanceId) async {
    try {
      final resolvedInstanceId = _resolveInstanceId(instanceId);
      final now = DateTime.now().toUtc();

      // Try lecture instance first
      final lectureInstance = await supabase
          .from('lectureinstance')
          .select('linstanceid, lectureofferingid')
          .eq('linstanceid', resolvedInstanceId)
          .maybeSingle();

      if (lectureInstance != null) {
        final lectureOfferingId = lectureInstance['lectureofferingid'];

        final enrollment = await supabase
            .from('lectureenrollment')
            .select('studentid')
            .eq('studentid', studentId)
            .eq('lectureofferingid', lectureOfferingId)
            .maybeSingle();

        if (enrollment == null) {
          throw Exception('You are not enrolled in this lecture');
        }

        final existing = await supabase
            .from('lectureattendance')
            .select()
            .eq('studentid', studentId)
            .eq('linstanceid', resolvedInstanceId)
            .maybeSingle();

        if (existing != null) {
          throw Exception('Attendance already marked');
        }

        await supabase.from('lectureattendance').insert({
          'studentid': studentId,
          'linstanceid': resolvedInstanceId,
          'ispresent': true,
          'scannedat': now.toIso8601String(),
        });

        return;
      }

      // Try section instance
      final sectionInstance = await supabase
          .from('sectioninstance')
          .select('sinstanceid, sectionofferingid')
          .eq('sinstanceid', resolvedInstanceId)
          .maybeSingle();

      if (sectionInstance == null) {
        throw Exception('Invalid QR code - instance not found');
      }

      final sectionOfferingId = sectionInstance['sectionofferingid'];

      final enrollment = await supabase
          .from('sectionenrollment')
          .select('studentid')
          .eq('studentid', studentId)
          .eq('sectionofferingid', sectionOfferingId)
          .maybeSingle();

      if (enrollment == null) {
        throw Exception('You are not enrolled in this section');
      }

      final existing = await supabase
          .from('sectionattendance')
          .select()
          .eq('studentid', studentId)
          .eq('sinstanceid', resolvedInstanceId)
          .maybeSingle();

      if (existing != null) {
        throw Exception('Attendance already marked');
      }

      await supabase.from('sectionattendance').insert({
        'studentid': studentId,
        'sinstanceid': resolvedInstanceId,
        'ispresent': true,
        'scannedat': now.toIso8601String(),
      });
    } on Exception {
      rethrow;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Supabase/Network Error: $e');
      throw Exception('Network error. Please check your connection.');
    }
  }

  String _resolveInstanceId(String raw) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is! Map<String, dynamic>) return raw;
      final wrappedPayload = parsed['d'];
      final signature = (parsed['s'] ?? '').toString();
      if (wrappedPayload is! String) return raw;
      if (signature.isEmpty) return raw;
      if (qrSigningSecret.isEmpty) {
        throw Exception('QR signing secret is not configured.');
      }

      final expectedSignature = Hmac(sha256, utf8.encode(qrSigningSecret))
          .convert(utf8.encode(wrappedPayload))
          .toString()
          .substring(0, 16);
      if (!_constantTimeEquals(signature, expectedSignature)) {
        throw Exception('Invalid QR signature.');
      }

      final inner = jsonDecode(wrappedPayload);
      if (inner is! Map<String, dynamic>) return raw;
      final expiryRaw = inner['exp'];
      final id = (inner['id'] ?? '').toString();
      final expiry =
      expiryRaw is num ? expiryRaw.toInt() : int.tryParse('$expiryRaw');
      if (id.isEmpty || expiry == null) return raw;
      if (DateTime.now().millisecondsSinceEpoch > expiry) {
        throw Exception('QR code expired. Please ask for a new QR.');
      }
      return id;
    } on FormatException {
      return raw;
    }
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }

  // ── Get attendance for student ─────────────────────────────────────────────

  Future<List<AttendanceModel>> getAttendanceForStudent(
      String studentId) async {
    try {
      // ── 1. Fetch lecture attendance (present rows) ───────────────────────
      final lectureAttendanceRows = await supabase
          .from('lectureattendance')
          .select('studentid, linstanceid, scannedat, ispresent')
          .eq('studentid', studentId);

      // ── 2. Fetch section attendance (present rows) ───────────────────────
      final sectionAttendanceRows = await supabase
          .from('sectionattendance')
          .select('studentid, sinstanceid, scannedat, ispresent')
          .eq('studentid', studentId);

      // ── 3. Fetch enrolled lecture offerings WITH course name ─────────────
      // FIX: Use explicit FK hint to avoid PostgREST ambiguity.
      final enrolledLectureOfferings =
      await supabase.from('lectureenrollment').select('''
            lectureofferingid,
            lecturecourseoffering!lectureenrollment_lectureofferingid_fkey(
              coursecode,
              course!lecturecourseoffering_coursecode_fkey(
                coursename
              )
            )
          ''').eq('studentid', studentId);

      final lectureOfferingIds = (enrolledLectureOfferings as List)
          .map((e) => e['lectureofferingid']?.toString())
          .whereType<String>()
          .toList();

      // Map: lectureofferingid → {courseCode, courseName}
      final lectureOfferingCourseMap = <String, Map<String, String>>{};
      for (final e in enrolledLectureOfferings) {
        final offeringId = e['lectureofferingid']?.toString() ?? '';
        final lco = e['lecturecourseoffering'] as Map<String, dynamic>? ?? {};
        final course = lco['course'] as Map<String, dynamic>? ?? {};
        lectureOfferingCourseMap[offeringId] = {
          'courseCode': lco['coursecode']?.toString() ?? '',
          'courseName': course['coursename']?.toString() ?? '',
        };
      }

      // ── 4. Fetch all lecture instances ──────────────────────────────────
      List<Map<String, dynamic>> allLectureInstances = [];
      if (lectureOfferingIds.isNotEmpty) {
        allLectureInstances = List<Map<String, dynamic>>.from(
          await supabase
              .from('lectureinstance')
              .select('linstanceid, lectureofferingid, meetingdate, starttime')
              .inFilter('lectureofferingid', lectureOfferingIds),
        );
      }

      // Map: linstanceid → lectureofferingid
      final lectureInstanceOfferingMap = <String, String>{};
      for (final inst in allLectureInstances) {
        final id = inst['linstanceid']?.toString() ?? '';
        final offeringId = inst['lectureofferingid']?.toString() ?? '';
        if (id.isNotEmpty) lectureInstanceOfferingMap[id] = offeringId;
      }

      // ── 5. Fetch enrolled section offerings WITH course name ─────────────
      // FIX: Use explicit FK hint `sectionenrollment_sectionofferingid_fkey`
      // to resolve PostgREST ambiguity caused by the duplicate FK on
      // sectioninstance (sectioninstance_sectionofferingid_fkey AND
      // fk_sectioninstance_offering both reference sectioncourseoffering).
      final enrolledSectionOfferings =
      await supabase.from('sectionenrollment').select('''
            sectionofferingid,
            sectioncourseoffering!sectionenrollment_sectionofferingid_fkey(
              coursecode,
              course!sectioncourseoffering_coursecode_fkey(
                coursename
              )
            )
          ''').eq('studentid', studentId);

      final sectionOfferingIds = (enrolledSectionOfferings as List)
          .map((e) => e['sectionofferingid']?.toString())
          .whereType<String>()
          .toList();

      // Map: sectionofferingid → {courseCode, courseName}
      final sectionOfferingCourseMap = <String, Map<String, String>>{};
      for (final e in enrolledSectionOfferings) {
        final offeringId = e['sectionofferingid']?.toString() ?? '';
        // FIX: key matches the explicit hint alias used above
        final sco = e['sectioncourseoffering'] as Map<String, dynamic>? ?? {};
        final course = sco['course'] as Map<String, dynamic>? ?? {};
        sectionOfferingCourseMap[offeringId] = {
          'courseCode': sco['coursecode']?.toString() ?? '',
          'courseName': course['coursename']?.toString() ?? '',
        };
      }

      // ── 6. Fetch all section instances ──────────────────────────────────
      List<Map<String, dynamic>> allSectionInstances = [];
      if (sectionOfferingIds.isNotEmpty) {
        allSectionInstances = List<Map<String, dynamic>>.from(
          await supabase
              .from('sectioninstance')
              .select('sinstanceid, sectionofferingid, meetingdate, starttime')
              .inFilter('sectionofferingid', sectionOfferingIds),
        );
      }

      // Map: sinstanceid → sectionofferingid
      final sectionInstanceOfferingMap = <String, String>{};
      for (final inst in allSectionInstances) {
        final id = inst['sinstanceid']?.toString() ?? '';
        final offeringId = inst['sectionofferingid']?.toString() ?? '';
        if (id.isNotEmpty) sectionInstanceOfferingMap[id] = offeringId;
      }

      // ── 7. Build scanned ID sets ────────────────────────────────────────
      final scannedLectureIds = <String>{};
      for (final row in lectureAttendanceRows) {
        final id = row['linstanceid']?.toString();
        if (id != null) scannedLectureIds.add(id);
      }

      final scannedSectionIds = <String>{};
      for (final row in sectionAttendanceRows) {
        final id = row['sinstanceid']?.toString();
        if (id != null) scannedSectionIds.add(id);
      }

      final result = <AttendanceModel>[];
      final now = DateTime.now();

      // ── 8. Present lecture records ──────────────────────────────────────
      for (final row in lectureAttendanceRows) {
        final instanceId = row['linstanceid']?.toString() ?? '';
        final offeringId = lectureInstanceOfferingMap[instanceId] ?? '';
        final courseInfo = lectureOfferingCourseMap[offeringId] ?? {};

        result.add(AttendanceModel.fromJsonWithType(
          row,
          AttendanceType.lecture,
          courseCode: courseInfo['courseCode'] ?? '',
          courseName: courseInfo['courseName'] ?? '',
        ));
      }

      // ── 9. Absent lecture records ───────────────────────────────────────
      for (final instance in allLectureInstances) {
        final id = instance['linstanceid']?.toString() ?? '';
        if (scannedLectureIds.contains(id)) continue;

        final meetingDateStr = instance['meetingdate']?.toString();
        if (meetingDateStr == null) continue;
        final meetingDate = DateTime.tryParse(meetingDateStr);
        if (meetingDate == null) continue;
        final meetingDay =
        DateTime(meetingDate.year, meetingDate.month, meetingDate.day);
        final today = DateTime(now.year, now.month, now.day);
        if (!meetingDay.isBefore(today)) continue;

        final offeringId = instance['lectureofferingid']?.toString() ?? '';
        final courseInfo = lectureOfferingCourseMap[offeringId] ?? {};

        result.add(AttendanceModel(
          studentId: studentId,
          instanceId: id,
          scanTime:
          _parseDateOrNow(instance['meetingdate'], instance['starttime']),
          status: 'Absent',
          type: AttendanceType.lecture,
          courseCode: courseInfo['courseCode'] ?? '',
          courseName: courseInfo['courseName'] ?? '',
        ));
      }

      // ── 10. Present section records ─────────────────────────────────────
      for (final row in sectionAttendanceRows) {
        final instanceId = row['sinstanceid']?.toString() ?? '';
        final offeringId = sectionInstanceOfferingMap[instanceId] ?? '';
        final courseInfo = sectionOfferingCourseMap[offeringId] ?? {};

        result.add(AttendanceModel.fromJsonWithType(
          row,
          AttendanceType.section,
          courseCode: courseInfo['courseCode'] ?? '',
          courseName: courseInfo['courseName'] ?? '',
        ));
      }

      // ── 11. Absent section records ──────────────────────────────────────
      for (final instance in allSectionInstances) {
        final id = instance['sinstanceid']?.toString() ?? '';
        if (scannedSectionIds.contains(id)) continue;

        final meetingDateStr = instance['meetingdate']?.toString();
        if (meetingDateStr == null) continue;
        final meetingDate = DateTime.tryParse(meetingDateStr);
        if (meetingDate == null) continue;
        final meetingDay =
        DateTime(meetingDate.year, meetingDate.month, meetingDate.day);
        final today = DateTime(now.year, now.month, now.day);
        if (!meetingDay.isBefore(today)) continue;

        final offeringId = instance['sectionofferingid']?.toString() ?? '';
        final courseInfo = sectionOfferingCourseMap[offeringId] ?? {};

        result.add(AttendanceModel(
          studentId: studentId,
          instanceId: id,
          scanTime:
          _parseDateOrNow(instance['meetingdate'], instance['starttime']),
          status: 'Absent',
          type: AttendanceType.section,
          courseCode: courseInfo['courseCode'] ?? '',
          courseName: courseInfo['courseName'] ?? '',
        ));
      }

      result.sort((a, b) => b.scanTime.compareTo(a.scanTime));
      return result;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ Supabase Error (getAttendanceForStudent): $e');
      }
      throw Exception('Failed to load attendance data');
    }
  }

  DateTime _parseDateOrNow(dynamic date, dynamic time) {
    try {
      if (date == null) return DateTime.now();
      final dateStr = date.toString();
      final timeStr = time?.toString() ?? '00:00:00';
      return DateTime.parse('${dateStr}T$timeStr');
    } catch (_) {
      return DateTime.now();
    }
  }

  // ── Get student rank among peers ───────────────────────────────────────────

  Future<Map<String, int?>> getStudentRank(String studentId) async {
    const empty = <String, int?>{
      'semesterRank': null,
      'semesterTotal': null,
      'cumulativeRank': null,
      'cumulativeTotal': null,
    };

    debugPrint('🔍 [RANK] getStudentRank START → studentId: $studentId');

    try {
      final batchKey = _extractBatchKeyFromStudentId(studentId);
      debugPrint('🧩 [RANK] Derived batch key: $batchKey');

      dynamic transcriptsRaw;
      if (batchKey != null && batchKey.isNotEmpty) {
        transcriptsRaw = await supabase
            .from('student_transcript')
            .select(
            'studentid, academicyear, semester, semester_gpa, cumulative_gpa, created_at')
            .ilike('studentid', '%-$batchKey')
            .order('created_at', ascending: false);
      } else {
        transcriptsRaw = await supabase
            .from('student_transcript')
            .select(
            'studentid, academicyear, semester, semester_gpa, cumulative_gpa, created_at')
            .order('created_at', ascending: false);
      }

      final transcripts = List<Map<String, dynamic>>.from(transcriptsRaw);
      debugPrint('📚 [RANK] Transcript rows fetched: ${transcripts.length}');
      if (transcripts.isEmpty) return empty;

      final myRows = transcripts
          .where((r) => r['studentid']?.toString() == studentId)
          .toList();
      if (myRows.isEmpty) {
        debugPrint('❌ [RANK] No transcript records for current student');
        return empty;
      }

      final myLatest = myRows.first;
      final myAcademicYear = myLatest['academicyear']?.toString();
      final mySemester = myLatest['semester']?.toString();
      final mySemesterGpa = _toDoubleOrNull(myLatest['semester_gpa']);

      final latestByStudent = <String, Map<String, dynamic>>{};
      for (final row in transcripts) {
        final sid = row['studentid']?.toString() ?? '';
        if (sid.isEmpty || latestByStudent.containsKey(sid)) continue;
        latestByStudent[sid] = row;
      }

      final cumulativePool = latestByStudent.entries
          .map((e) => {
        'studentid': e.key,
        'gpa': _toDoubleOrNull(e.value['cumulative_gpa'])
      })
          .where((e) => e['gpa'] != null)
          .toList();

      cumulativePool.sort(
            (a, b) => (b['gpa'] as double).compareTo(a['gpa'] as double),
      );

      final cumulativeRank =
      cumulativePool.indexWhere((e) => e['studentid'] == studentId);
      final cumulativeTotal = cumulativePool.length;

      int? semesterRank;
      int? semesterTotal;
      if (myAcademicYear != null &&
          myAcademicYear.isNotEmpty &&
          mySemester != null &&
          mySemester.isNotEmpty &&
          mySemesterGpa != null) {
        final latestTermByStudent = <String, Map<String, dynamic>>{};
        for (final row in transcripts) {
          final sid = row['studentid']?.toString() ?? '';
          if (sid.isEmpty) continue;
          final year = row['academicyear']?.toString() ?? '';
          final sem = row['semester']?.toString() ?? '';
          if (year != myAcademicYear || sem != mySemester) continue;
          if (!latestTermByStudent.containsKey(sid)) {
            latestTermByStudent[sid] = row;
          }
        }

        final semesterPool = latestTermByStudent.entries
            .map((e) => {
          'studentid': e.key,
          'gpa': _toDoubleOrNull(e.value['semester_gpa'])
        })
            .where((e) => e['gpa'] != null)
            .toList();

        semesterPool.sort(
              (a, b) => (b['gpa'] as double).compareTo(a['gpa'] as double),
        );

        final idx =
        semesterPool.indexWhere((e) => e['studentid'] == studentId);
        semesterRank = idx == -1 ? null : idx + 1;
        semesterTotal = semesterPool.length;
      }

      final safeCumulativeRank =
      cumulativeRank == -1 ? null : cumulativeRank + 1;

      debugPrint(
          '🎯 [RANK] FINAL → Semester: #$semesterRank/$semesterTotal | Cumulative: #$safeCumulativeRank/$cumulativeTotal');

      return {
        'semesterRank': semesterRank,
        'semesterTotal': semesterTotal,
        'cumulativeRank': safeCumulativeRank,
        'cumulativeTotal': cumulativeTotal == 0 ? null : cumulativeTotal,
      };
    } catch (e, stack) {
      debugPrint('💥 [RANK] EXCEPTION in getStudentRank: $e\n$stack');
      return empty;
    }
  }

  String? _extractBatchKeyFromStudentId(String studentId) {
    final cleaned = studentId.trim();
    if (cleaned.isEmpty) return null;
    final parts = cleaned.split('-');
    if (parts.length < 2) return null;
    final last = parts.last.toUpperCase();
    final looksLikeBatch = RegExp(r'^[FS]\d{4}$').hasMatch(last);
    return looksLikeBatch ? last : null;
  }

  // ── Get attendance for lecture ─────────────────────────────────────────────

  Future<List<AttendanceModel>> getAttendanceForLecture(
      String instanceId) async {
    try {
      final response = await supabase.from('lectureattendance').select('''
        studentid,
        linstanceid,
        scannedat,
        ispresent
      ''').eq('linstanceid', instanceId);

      return response.map((json) => AttendanceModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Supabase Error: $e');
      throw Exception('Failed to load attendance data');
    }
  }

  // ── Student dashboard ──────────────────────────────────────────────────────

  Future<StudentDashboard?> getStudentDashboard(String studentId) async {
    try {
      if (kDebugMode) {
        debugPrint('🔍 Fetching dashboard for student: $studentId');
      }

      final response = await supabase.from('student').select('''
        studentid,
        fullname,
        major,
        academiclevel,
        currentgpa,
        cumulativegpa
      ''').eq('studentid', studentId).maybeSingle();

      if (response == null) {
        if (kDebugMode) debugPrint('❌ Student not found');
        return null;
      }

      String currentSemester = 'N/A';

      try {
        final enrollments = await supabase.from('lectureenrollment').select('''
              lectureofferingid,
              lecturecourseoffering!lectureenrollment_lectureofferingid_fkey(
                semester,
                academicyear
              )
            ''').eq('studentid', studentId);

        if (enrollments.isNotEmpty) {
          final sorted = List<Map<String, dynamic>>.from(enrollments);
          sorted.sort((a, b) {
            final aOffering =
            a['lecturecourseoffering'] as Map<String, dynamic>?;
            final bOffering =
            b['lecturecourseoffering'] as Map<String, dynamic>?;
            if (aOffering == null || bOffering == null) return 0;
            final aYear = aOffering['academicyear']?.toString() ?? '';
            final bYear = bOffering['academicyear']?.toString() ?? '';
            final aSem = aOffering['semester']?.toString() ?? '';
            final bSem = bOffering['semester']?.toString() ?? '';
            final yearComp = bYear.compareTo(aYear);
            if (yearComp != 0) return yearComp;
            if (aSem == 'FALL' && bSem == 'SPRING') return -1;
            if (aSem == 'SPRING' && bSem == 'FALL') return 1;
            return 0;
          });

          final latest = sorted.first;
          final offering =
          latest['lecturecourseoffering'] as Map<String, dynamic>?;
          if (offering != null) {
            final semester = offering['semester']?.toString() ?? '';
            final year = offering['academicyear']?.toString() ?? '';
            if (semester.isNotEmpty && year.isNotEmpty) {
              currentSemester = '$semester $year';
            } else if (semester.isNotEmpty) {
              currentSemester = semester;
            }
          }
        }
      } catch (e) {
        if (kDebugMode) debugPrint('❌ Error fetching semester: $e');
      }

      final gpaValue = response['currentgpa'] ?? response['cumulativegpa'] ?? 0;
      return StudentDashboard(
        fullName: response['fullname'] ?? 'Unknown',
        major: response['major'] ?? 'Unknown',
        academicLevel: response['academiclevel']?.toString() ?? '0',
        semester: currentSemester,
        gpa: (gpaValue as num).toDouble(),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error in getStudentDashboard: $e');
      rethrow;
    }
  }

  // ── Current courses ────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getCurrentCourses(String studentId) async {
    try {
      final data = await supabase.from('lectureenrollment').select('''
        lectureofferingid,
        lecturecourseoffering!lectureenrollment_lectureofferingid_fkey (
          lectureofferingid,
          academicyear,
          semester,
          coursecode,
          facultysnn,
          course!lecturecourseoffering_coursecode_fkey (
            coursecode,
            coursename,
            credithours,
            haslab
          )
        )
      ''').eq('studentid', studentId);

      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error fetching courses: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getGpaCourseOptions(
      String studentId) async {
    try {
      final raw = await supabase
          .from('course')
          .select('coursecode, coursename, credithours')
          .order('coursename', ascending: true);

      final courses = List<Map<String, dynamic>>.from(raw as List);
      final seen = <String>{};
      final List<Map<String, dynamic>> out = [];
      for (final c in courses) {
        final code = c['coursecode']?.toString().trim() ?? '';
        final name = c['coursename']?.toString().trim();
        int hours = c['credithours'] is int
            ? c['credithours'] as int
            : int.tryParse(c['credithours']?.toString() ?? '') ?? 3;
        if (name == null || name.isEmpty) continue;
        if (hours != 3 && hours != 6) hours = 3;
        final key = '$code|$name|$hours';
        if (seen.contains(key)) continue;
        seen.add(key);
        out.add({'code': code, 'name': name, 'credits': hours});
      }
      out.sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
      return out;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error fetching GPA course options: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getCurrentCoursesWithEvaluations(
      String studentId) async {
    final courses = await getCurrentCourses(studentId);
    if (courses.isEmpty) return courses;

    final offeringIds = courses
        .map((c) => c['lectureofferingid']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();

    final evaluationsByOffering =
    await _getEvaluationsForOfferings(studentId, offeringIds);

    return courses.map((course) {
      final copy = Map<String, dynamic>.from(course);
      final offeringId = copy['lectureofferingid']?.toString();
      final eval =
      offeringId != null ? evaluationsByOffering[offeringId] : null;
      if (eval != null) copy['evaluation'] = eval;
      return copy;
    }).toList();
  }

  Future<Map<String, Map<String, dynamic>>> _getEvaluationsForOfferings(
      String studentId,
      List<String> lectureOfferingIds,
      ) async {
    if (lectureOfferingIds.isEmpty) return {};
    try {
      final rows = await supabase
          .from('evaluationsheet')
          .select('''
            studentid,
            lectureofferingid,
            midterm,
            labscore,
            finalexam,
            totalgrade,
            lettergrade,
            gradepoint,
            assignments,
            quizzes,
            lecture_attendance,
            section_attendance
          ''')
          .eq('studentid', studentId)
          .inFilter('lectureofferingid', lectureOfferingIds);

      final result = <String, Map<String, dynamic>>{};
      for (final row in List<Map<String, dynamic>>.from(rows)) {
        final offeringId = row['lectureofferingid']?.toString();
        if (offeringId == null || offeringId.isEmpty) continue;

        final assignments = _toDoubleOrNull(row['assignments']) ?? 0.0;
        final quizzes = _toDoubleOrNull(row['quizzes']) ?? 0.0;
        double lectureAttendance =
        (_toDoubleOrNull(row['lecture_attendance']) ?? 0.0).clamp(0.0, 7.0);
        double sectionAttendance =
        (_toDoubleOrNull(row['section_attendance']) ?? 0.0).clamp(0.0, 3.0);
        final attendance =
            (lectureAttendance / 7.0) * 7.5 + (sectionAttendance / 3.0) * 2.5;
        final yearwork = (assignments + quizzes).clamp(0.0, 10.0);

        final ev = <String, dynamic>{
          'studentid': row['studentid'],
          'lectureofferingid': row['lectureofferingid'],
          'midterm': _toDoubleOrNull(row['midterm']),
          'yearwork': yearwork,
          'labscore': _toDoubleOrNull(row['labscore']),
          'finalexam': _toDoubleOrNull(row['finalexam']),
          'attendance': attendance,
          'totalgrade': _toDoubleOrNull(row['totalgrade']),
          'lettergrade': row['lettergrade'],
          'gradepoint': _toDoubleOrNull(row['gradepoint']),
          'assignments': assignments,
          'quizzes': quizzes,
          'lecture_attendance': lectureAttendance,
          'section_attendance': sectionAttendance,
        };
        _fillTotalAndLetterIfNull(ev);
        result[offeringId] = ev;
      }
      return result;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error fetching evaluations batch: $e');
      return {};
    }
  }

  Future<Map<String, dynamic>?> getEvaluationForCourse(
      String studentId,
      String lectureOfferingId,
      ) async {
    try {
      final response = await supabase
          .from('evaluationsheet')
          .select('''
            studentid,
            lectureofferingid,
            midterm,
            labscore,
            finalexam,
            totalgrade,
            lettergrade,
            gradepoint,
            assignments,
            quizzes,
            lecture_attendance,
            section_attendance
          ''')
          .eq('studentid', studentId)
          .eq('lectureofferingid', lectureOfferingId)
          .maybeSingle();

      if (response == null) return null;

      final assignments = _toDoubleOrNull(response['assignments']) ?? 0.0;
      final quizzes = _toDoubleOrNull(response['quizzes']) ?? 0.0;
      double lectureAttendance =
      (_toDoubleOrNull(response['lecture_attendance']) ?? 0.0)
          .clamp(0.0, 7.0);
      double sectionAttendance =
      (_toDoubleOrNull(response['section_attendance']) ?? 0.0)
          .clamp(0.0, 3.0);
      final attendance =
          (lectureAttendance / 7.0) * 7.5 + (sectionAttendance / 3.0) * 2.5;
      final yearwork = (assignments + quizzes).clamp(0.0, 10.0);

      final evaluation = <String, dynamic>{
        'studentid': response['studentid'],
        'lectureofferingid': response['lectureofferingid'],
        'midterm': _toDoubleOrNull(response['midterm']),
        'yearwork': yearwork,
        'labscore': _toDoubleOrNull(response['labscore']),
        'finalexam': _toDoubleOrNull(response['finalexam']),
        'attendance': attendance,
        'totalgrade': _toDoubleOrNull(response['totalgrade']),
        'lettergrade': response['lettergrade'],
        'gradepoint': _toDoubleOrNull(response['gradepoint']),
        'assignments': assignments,
        'quizzes': quizzes,
        'lecture_attendance': lectureAttendance,
        'section_attendance': sectionAttendance,
      };
      _fillTotalAndLetterIfNull(evaluation);
      return evaluation;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error fetching evaluation: $e');
      return null;
    }
  }

  static void _fillTotalAndLetterIfNull(Map<String, dynamic> evaluation) {
    final hasFinal = evaluation['finalexam'] != null;
    if (!hasFinal) return;
    if (evaluation['totalgrade'] != null && evaluation['lettergrade'] != null) {
      return;
    }
    double earned = 0;
    void add(num? value) {
      if (value != null) earned += value.toDouble();
    }

    add(evaluation['midterm'] as num?);
    add(evaluation['yearwork'] as num?);
    add(evaluation['attendance'] as num?);
    final lab = evaluation['labscore'] as num?;
    if (lab != null && lab.toDouble() > 0) add(lab);
    add(evaluation['finalexam'] as num?);
    final total = earned.clamp(0.0, 100.0);
    if (evaluation['totalgrade'] == null) evaluation['totalgrade'] = total;
    if (evaluation['lettergrade'] == null ||
        (evaluation['lettergrade'] as String?).toString().trim().isEmpty) {
      evaluation['lettergrade'] = totalToLetter(total);
    }
  }

  double? _toDoubleOrNull(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  Future<StudentModel?> getStudentById(String studentId) async {
    try {
      final response = await supabase.from('student').select('''
        studentid,
        fullname,
        email,
        major,
        academiclevel,
        currentgpa,
        cumulativegpa,
        totalcredithoursearned
      ''').eq('studentid', studentId).maybeSingle();

      if (response == null) return null;
      return StudentModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error fetching student: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> searchCourses(
      String studentId, String query) async {
    try {
      final allCourses = await getCurrentCoursesWithEvaluations(studentId);
      return allCourses.where((course) {
        final courseName = course['lecturecourseoffering']?['course']
        ?['coursename']
            ?.toString()
            .toLowerCase() ??
            '';
        final courseCode = course['lecturecourseoffering']?['course']
        ?['coursecode']
            ?.toString()
            .toLowerCase() ??
            '';
        final q = query.toLowerCase();
        return courseName.contains(q) || courseCode.contains(q);
      }).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error searching courses: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> searchFaculty(
      String studentId, String query) async {
    try {
      final enrollments = await supabase
          .from('lectureenrollment')
          .select('lectureofferingid')
          .eq('studentid', studentId);

      if (enrollments.isEmpty) return [];

      final offeringIds =
      enrollments.map((e) => e['lectureofferingid'] as String).toList();

      final result = await supabase
          .from('lecturecourseoffering')
          .select('''
            lectureofferingid,
            faculty!lecturecourseoffering_facultysnn_fkey (
              facultysnn,
              fullname,
              email,
              depcode
            )
          ''')
          .inFilter('lectureofferingid', offeringIds)
          .ilike('faculty.fullname', '%$query%');

      return List<Map<String, dynamic>>.from(result);
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error searching faculty: $e');
      rethrow;
    }
  }
}