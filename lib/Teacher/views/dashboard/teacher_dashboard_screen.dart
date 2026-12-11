import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../generate code offline/offline_live_attendance_cubit.dart';
import '../../../services/app_storage_service.dart';
import '../../../services/storage_keys.dart';
import '../../../offlline scan QR/ConnectivityService.dart';
import '../../../generate code offline/offline_session_service.dart';
import '../../../shared/utils/error_messages.dart';
import '../../../shared/widgets/offline_cached_banner.dart';
import '../../../shared/widgets/animated_gradient_background.dart';
import '../../../shared/widgets/skeleton/skeleton_loader.dart';
import '../../../shared/widgets/skeleton/teacher_dashboard_skeleton.dart';
import '../../../shared/widgets/teacher_style_snackbar.dart';
import '../../services/repositories/live_attendance_repository.dart';
import '../../services/statistics_service.dart';
import '../../viewmodels/dashboard/teacher_dashboard_cubit.dart';
import '../../viewmodels/dashboard/teacher_dashboard_state.dart';
import '../../viewmodels/live_attendance/live_attendance_cubit.dart';
import '../../widgets/profile_header_widget.dart';
import '../widgets/custom_app_bar.dart';
import '../live_attendance/live_attendance_screen.dart';
import '../past session screen.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MTI BRAND COLORS
// ─────────────────────────────────────────────────────────────────────────────
class _MTI {
  // Primary
  static const Color blue        = Color(0xFF3B82F6);
  static const Color blueDark    = Color(0xFF2563EB);
  static const Color blueLight   = Color(0xFFEAF1FF);

  // Accent
  static const Color orange      = Color(0xFFF58220);
  static const Color orangeMid   = Color(0xFFF9D8BB);

  // Neutral
  static const Color gray        = Color(0xFF6B7280);
  static const Color grayLight   = Color(0xFFF7F8FC);
  static const Color grayBorder  = Color(0xFFE5E7EB);
  static const Color grayDark    = Color(0xFF3A3B3D);
  static const Color pageBgLight = Color(0xFFF5F7FC);

  // Semantic
  static const Color success     = Color(0xFF1A7A5E);
  static const Color successBg   = Color(0xFFE3F5EF);
  static const Color successBorder = Color(0xFFB0DDD1);

  static const Color warning     = Color(0xFFB85C00);
  static const Color warningBg   = Color(0xFFFEF0E3);

  static const Color danger      = Color(0xFF9B2626);
  static const Color dangerBg    = Color(0xFFFAEAEA);

  // Dark theme surfaces
  static const Color darkSurface = Color(0xFF1A1F2E);
  static const Color darkCard    = Color(0xFF222840);
  static const Color darkBorder  = Color(0xFF2E3652);
}

// ─────────────────────────────────────────────────────────────────────────────
// STAT CARD PALETTE
// ─────────────────────────────────────────────────────────────────────────────
class _Palette {
  static const Color green       = Color(0xFF25B787);
  static const Color greenBg     = Color(0xFFDAF3EC);
  static const Color cyan        = Color(0xFF2DB6D3);
  static const Color cyanBg      = Color(0xFFDDF2F9);
  static const Color purple      = Color(0xFF7D70D7);
  static const Color purpleBg    = Color(0xFFEFECFB);
}

class ResponsiveBreakpoints {
  static const double mobile  = 600;
  static const double tablet  = 900;
  static const double desktop = 1200;
}

class CachedCourse {
  final String offeringId;
  final String courseTitle;
  final String courseCode;
  final String schedule;

  CachedCourse({
    required this.offeringId,
    required this.courseTitle,
    required this.courseCode,
    required this.schedule,
  });

  factory CachedCourse.fromMap(Map<String, dynamic> map) {
    return CachedCourse(
      offeringId:  map['offeringId']  ?? '',
      courseTitle: map['courseTitle'] ?? '',
      courseCode:  map['courseCode']  ?? '',
      schedule:    map['schedule']    ?? '',
    );
  }
}

class _CourseAccent {
  final Color iconBg;
  final Color iconColor;
  final Color codeBg;
  final Color codeText;
  final Color qrBg;

  const _CourseAccent({
    required this.iconBg,
    required this.iconColor,
    required this.codeBg,
    required this.codeText,
    required this.qrBg,
  });
}

const List<_CourseAccent> _courseAccents = [
  _CourseAccent(
    iconBg:    _MTI.blueLight,
    iconColor: _MTI.blue,
    codeBg:    _MTI.blueLight,
    codeText:  _MTI.blueDark,
    qrBg:      _MTI.blue,
  ),
  _CourseAccent(
    iconBg:    Color(0xFFE6F0FF),
    iconColor: Color(0xFF3B82F6),
    codeBg:    Color(0xFFE6F0FF),
    codeText:  Color(0xFF2563EB),
    qrBg:      Color(0xFF3B82F6),
  ),
  _CourseAccent(
    iconBg:    Color(0xFFEAF3FF),
    iconColor: Color(0xFF2563EB),
    codeBg:    Color(0xFFEAF3FF),
    codeText:  Color(0xFF1D4ED8),
    qrBg:      Color(0xFF2563EB),
  ),
  _CourseAccent(
    iconBg:    Color(0xFFDDEBFF),
    iconColor: Color(0xFF1D4ED8),
    codeBg:    Color(0xFFDDEBFF),
    codeText:  Color(0xFF1E40AF),
    qrBg:      Color(0xFF1D4ED8),
  ),
];

_CourseAccent _accentForIndex(int index) =>
    _courseAccents[index % _courseAccents.length];

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class _CourseInsight {
  final String courseCode;
  final String courseTitle;
  final double attendanceRate;
  final int totalStudents;
  final int presentToday;
  final double avgGrade;
  final String letterGrade;

  _CourseInsight({
    required this.courseCode,
    required this.courseTitle,
    required this.attendanceRate,
    required this.totalStudents,
    required this.presentToday,
    required this.avgGrade,
    required this.letterGrade,
  });

  // ── Serialization ──────────────────────────────────────────────────────────

  Map<String, dynamic> toMap() => {
    'courseCode':     courseCode,
    'courseTitle':    courseTitle,
    'attendanceRate': attendanceRate,
    'totalStudents':  totalStudents,
    'presentToday':   presentToday,
    'avgGrade':       avgGrade,
    'letterGrade':    letterGrade,
  };

  factory _CourseInsight.fromMap(Map<String, dynamic> map) => _CourseInsight(
    courseCode:     map['courseCode']     as String? ?? '',
    courseTitle:    map['courseTitle']    as String? ?? '',
    attendanceRate: (map['attendanceRate'] as num?)?.toDouble() ?? 0.0,
    totalStudents:  (map['totalStudents']  as num?)?.toInt()    ?? 0,
    presentToday:   (map['presentToday']   as num?)?.toInt()    ?? 0,
    avgGrade:       (map['avgGrade']       as num?)?.toDouble() ?? 0.0,
    letterGrade:    map['letterGrade']    as String? ?? '-',
  );
}

class _AtRiskStudent {
  final String name;
  final String studentId;
  final double attendanceRate;
  final double? currentGrade;
  final String courseName;

  _AtRiskStudent({
    required this.name,
    required this.studentId,
    required this.attendanceRate,
    this.currentGrade,
    required this.courseName,
  });

  // ── Serialization ──────────────────────────────────────────────────────────

  Map<String, dynamic> toMap() => {
    'name':           name,
    'studentId':      studentId,
    'attendanceRate': attendanceRate,
    'currentGrade':   currentGrade,
    'courseName':     courseName,
  };

  factory _AtRiskStudent.fromMap(Map<String, dynamic> map) => _AtRiskStudent(
    name:           map['name']        as String? ?? '',
    studentId:      map['studentId']   as String? ?? '',
    attendanceRate: (map['attendanceRate'] as num?)?.toDouble() ?? 0.0,
    currentGrade:   (map['currentGrade']   as num?)?.toDouble(),
    courseName:     map['courseName']  as String? ?? '',
  );
}

class _WeeklyAttendanceTrend {
  final int weekNumber;
  final double rate;

  _WeeklyAttendanceTrend({required this.weekNumber, required this.rate});

  // ── Serialization ──────────────────────────────────────────────────────────

  Map<String, dynamic> toMap() => {
    'weekNumber': weekNumber,
    'rate':       rate,
  };

  factory _WeeklyAttendanceTrend.fromMap(Map<String, dynamic> map) =>
      _WeeklyAttendanceTrend(
        weekNumber: (map['weekNumber'] as num?)?.toInt()    ?? 0,
        rate:       (map['rate']       as num?)?.toDouble() ?? 0.0,
      );
}

class _DashboardInsights {
  final List<_CourseInsight>          courseInsights;
  final List<_AtRiskStudent>          atRiskStudents;
  final List<_WeeklyAttendanceTrend>  weeklyTrend;
  final int    totalSessionsHeld;
  final double overallAttendanceRate;
  final int    studentsAbove90Attendance;
  final String? bestPerformingCourse;
  final String? mostAttendedCourse;
  final int    upcomingWeeksLeft;
  final int    currentWeek;
  final int    totalWeeks;

  _DashboardInsights({
    required this.courseInsights,
    required this.atRiskStudents,
    required this.weeklyTrend,
    required this.totalSessionsHeld,
    required this.overallAttendanceRate,
    required this.studentsAbove90Attendance,
    this.bestPerformingCourse,
    this.mostAttendedCourse,
    required this.upcomingWeeksLeft,
    required this.currentWeek,
    required this.totalWeeks,
  });

  // ── Serialization ──────────────────────────────────────────────────────────

  Map<String, dynamic> toMap() => {
    'courseInsights':            courseInsights.map((c) => c.toMap()).toList(),
    'atRiskStudents':            atRiskStudents.map((s) => s.toMap()).toList(),
    'weeklyTrend':               weeklyTrend.map((t) => t.toMap()).toList(),
    'totalSessionsHeld':         totalSessionsHeld,
    'overallAttendanceRate':     overallAttendanceRate,
    'studentsAbove90Attendance': studentsAbove90Attendance,
    'bestPerformingCourse':      bestPerformingCourse,
    'mostAttendedCourse':        mostAttendedCourse,
    'upcomingWeeksLeft':         upcomingWeeksLeft,
    'currentWeek':               currentWeek,
    'totalWeeks':                totalWeeks,
  };

  factory _DashboardInsights.fromMap(Map<String, dynamic> map) =>
      _DashboardInsights(
        courseInsights: (map['courseInsights'] as List<dynamic>? ?? [])
            .map((e) => _CourseInsight.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        atRiskStudents: (map['atRiskStudents'] as List<dynamic>? ?? [])
            .map((e) => _AtRiskStudent.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        weeklyTrend: (map['weeklyTrend'] as List<dynamic>? ?? [])
            .map((e) => _WeeklyAttendanceTrend.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        totalSessionsHeld:         (map['totalSessionsHeld']         as num?)?.toInt()    ?? 0,
        overallAttendanceRate:     (map['overallAttendanceRate']     as num?)?.toDouble() ?? 0.0,
        studentsAbove90Attendance: (map['studentsAbove90Attendance'] as num?)?.toInt()    ?? 0,
        bestPerformingCourse:       map['bestPerformingCourse']      as String?,
        mostAttendedCourse:         map['mostAttendedCourse']        as String?,
        upcomingWeeksLeft:         (map['upcomingWeeksLeft']         as num?)?.toInt()    ?? 6,
        currentWeek:               (map['currentWeek']               as num?)?.toInt()    ?? 0,
        totalWeeks:                (map['totalWeeks']                as num?)?.toInt()    ?? 0,
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// INSIGHTS CACHE SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class _InsightsCacheService {
  static const String _insightsKeyPrefix    = 'cached_insights_';
  static const String _insightsTimePrefix   = 'cached_insights_time_';
  // Cache is considered fresh for 1 hour
  static const Duration _cacheTtl           = Duration(hours: 1);

  /// Persists [insights] to local storage under [facultyId].
  Future<void> cacheInsights(String facultyId, _DashboardInsights insights) async {
    try {
      final key     = '$_insightsKeyPrefix$facultyId';
      final timeKey = '$_insightsTimePrefix$facultyId';
      await AppStorageService.setString(key, jsonEncode(insights.toMap()));
      await AppStorageService.setString(timeKey, DateTime.now().toIso8601String());
      debugPrint('✅ [InsightsCache] Saved insights for $facultyId');
    } catch (e) {
      debugPrint('⚠️  [InsightsCache] Failed to save: $e');
    }
  }

  /// Returns the cached [_DashboardInsights] for [facultyId], or null if none.
  Future<_DashboardInsights?> getCachedInsights(String facultyId) async {
    try {
      final key  = '$_insightsKeyPrefix$facultyId';
      final json = await AppStorageService.getString(key);
      if (json == null || json.isEmpty) return null;
      final map  = Map<String, dynamic>.from(jsonDecode(json) as Map);
      debugPrint('📦 [InsightsCache] Loaded cached insights for $facultyId');
      return _DashboardInsights.fromMap(map);
    } catch (e) {
      debugPrint('⚠️  [InsightsCache] Failed to load: $e');
      return null;
    }
  }

  /// Returns the timestamp of the last successful cache write.
  Future<DateTime?> getLastCacheTime(String facultyId) async {
    try {
      final timeKey = '$_insightsTimePrefix$facultyId';
      final raw     = await AppStorageService.getString(timeKey);
      if (raw == null) return null;
      return DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  /// Returns true when cache is older than [_cacheTtl] or doesn't exist.
  Future<bool> isStale(String facultyId) async {
    final t = await getLastCacheTime(facultyId);
    if (t == null) return true;
    return DateTime.now().difference(t) > _cacheTtl;
  }

  /// Removes all cached insight data for [facultyId].
  Future<void> clearCache(String facultyId) async {
    try {
      await AppStorageService.remove('$_insightsKeyPrefix$facultyId');
      await AppStorageService.remove('$_insightsTimePrefix$facultyId');
    } catch (_) {}
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// INSIGHTS SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class _InsightsService {
  final _db           = Supabase.instance.client;
  final _insightsCache = _InsightsCacheService();

  Future<_DashboardInsights> fetchInsights(String facultyId, String role) async {
    try {
      debugPrint('════════════════════════════════════════════════════');
      debugPrint('✨ [DashboardInsights] Starting fetch');
      debugPrint('   facultyId: $facultyId | role: $role');
      debugPrint('════════════════════════════════════════════════════');

      List<_CourseInsight> courseInsights = [];
      int totalScannedSessions = 0;
      List<_AtRiskStudent> atRiskStudents = [];
      List<_WeeklyAttendanceTrend> weeklyTrend = [];
      final Map<int, List<int>> weeklyAggregate = {};
      final Map<String, int> globalPresentByStudent = {};
      final Map<String, int> globalPossibleByStudent = {};
      final Set<String> allStudentIds = <String>{};
      int overallPresentAll = 0;
      int overallPossibleAll = 0;
      int detectedCurrentWeek = 0;
      int detectedTotalWeeks = 0;
      final nowDate = DateTime.now();
      final today = DateTime(nowDate.year, nowDate.month, nowDate.day);

      void updateWeekWindow(Map<String, dynamic> inst) {
        final week = (inst['weeknumber'] as num?)?.toInt() ?? 0;
        if (week <= 0) return;
        if (week > detectedTotalWeeks) detectedTotalWeeks = week;

        final rawDate = inst['meetingdate']?.toString();
        final parsed = rawDate == null ? null : DateTime.tryParse(rawDate);
        if (parsed == null) return;
        final meetingDay = DateTime(parsed.year, parsed.month, parsed.day);
        if (!meetingDay.isAfter(today) && week > detectedCurrentWeek) {
          detectedCurrentWeek = week;
        }
      }

      void addWeeklyAggregate(int week, int present, int total) {
        if (week <= 0 || total <= 0) return;
        weeklyAggregate.putIfAbsent(week, () => [0, 0]);
        weeklyAggregate[week]![0] += present;
        weeklyAggregate[week]![1] += total;
      }

      if (role == 'teacher_assistant') {
        final taData = (await _db
            .from('sectionta')
            .select('sectionofferingid, sectioncourseoffering(coursecode, course(coursename))')
            .eq('tasnn', facultyId)) as List<dynamic>;

        if (taData.isEmpty) return _empty();

        for (final section in taData) {
          final sectionId   = section['sectionofferingid'] as String? ?? '';
          final offering    = section['sectioncourseoffering'];
          final courseCode  = offering?['coursecode']          as String? ?? '';
          final courseTitle = offering?['course']?['coursename'] as String? ?? courseCode;

          final instances = (await _db
              .from('sectioninstance')
              .select('sinstanceid, weeknumber, meetingdate')
              .eq('sectionofferingid', sectionId)) as List<dynamic>;
          for (final inst in instances) {
            updateWeekWindow(Map<String, dynamic>.from(inst as Map));
          }
          final instanceIds = instances.map((i) => i['sinstanceid'] as String).toList();

          final enrolled = (await _db
              .from('sectionenrollment')
              .select('studentid')
              .eq('sectionofferingid', sectionId)) as List<dynamic>;
          final enrolledIds   = enrolled.map((e) => e['studentid'] as String).toList();
          final totalStudents = enrolledIds.length;

          if (totalStudents == 0 || instanceIds.isEmpty) continue;

          final attendanceRecords = (await _db
              .from('sectionattendance')
              .select('studentid, sinstanceid')
              .inFilter('sinstanceid', instanceIds)
              .eq('ispresent', true)) as List<dynamic>;

          final instancesWithScans = attendanceRecords
              .map((a) => a['sinstanceid'] as String)
              .toSet();
          final scannedInstanceIds =
          instanceIds.where((iid) => instancesWithScans.contains(iid)).toList();

          if (scannedInstanceIds.isEmpty) continue;

          totalScannedSessions += scannedInstanceIds.length;
          final totalPossible  = totalStudents * scannedInstanceIds.length;
          final totalPresent   = attendanceRecords.length;
          overallPossibleAll += totalPossible;
          overallPresentAll += totalPresent;
          final attendanceRate =
          totalPossible > 0 ? (totalPresent / totalPossible) * 100 : 0.0;

          final lastScannedId = instanceIds.lastWhere(
                  (iid) => instancesWithScans.contains(iid),
              orElse: () => '');
          final presentToday = lastScannedId.isNotEmpty
              ? attendanceRecords
              .where((a) => a['sinstanceid'] == lastScannedId)
              .length
              : 0;

          courseInsights.add(_CourseInsight(
            courseCode: courseCode, courseTitle: courseTitle,
            attendanceRate: attendanceRate, totalStudents: totalStudents,
            presentToday: presentToday, avgGrade: 0, letterGrade: '-',
          ));

          final Map<String, int> studentPresence = {};
          for (final r in attendanceRecords) {
            final sid = r['studentid'] as String;
            studentPresence[sid] = (studentPresence[sid] ?? 0) + 1;
          }

          final hasEnoughData = scannedInstanceIds.length >= 3;
          for (final sid in enrolledIds) {
            final present = studentPresence[sid] ?? 0;
            final rate    = (present / scannedInstanceIds.length) * 100;
            globalPresentByStudent[sid] =
                (globalPresentByStudent[sid] ?? 0) + present;
            globalPossibleByStudent[sid] =
                (globalPossibleByStudent[sid] ?? 0) + scannedInstanceIds.length;
            allStudentIds.add(sid);
            if (rate < 75 && hasEnoughData) {
              atRiskStudents.add(_AtRiskStudent(
                  name: sid, studentId: sid,
                  attendanceRate: rate, courseName: courseTitle));
            }
          }

          final Map<String, int> presentByInstance = {};
          for (final record in attendanceRecords) {
            final iid = record['sinstanceid'] as String?;
            if (iid == null) continue;
            presentByInstance[iid] = (presentByInstance[iid] ?? 0) + 1;
          }
          for (final inst in instances) {
            final week = (inst['weeknumber'] as num?)?.toInt() ?? 0;
            final iid = inst['sinstanceid'] as String? ?? '';
            if (!instancesWithScans.contains(iid)) continue;
            final presentCount = presentByInstance[iid] ?? 0;
            addWeeklyAggregate(week, presentCount, totalStudents);
          }
        }
      } else {
        final facultyData = (await _db
            .from('lecturecourseoffering')
            .select('lectureofferingid, coursecode, course(coursename)')
            .eq('facultysnn', facultyId)) as List<dynamic>;

        if (facultyData.isEmpty) return _empty();

        for (final offering in facultyData) {
          final offeringId  = offering['lectureofferingid'] as String? ?? '';
          final courseCode  = offering['coursecode']        as String? ?? '';
          final courseTitle =
              (offering['course']?['coursename'] as String?) ?? courseCode;

          final instances = (await _db
              .from('lectureinstance')
              .select('linstanceid, weeknumber, meetingdate')
              .eq('lectureofferingid', offeringId)) as List<dynamic>;
          for (final inst in instances) {
            updateWeekWindow(Map<String, dynamic>.from(inst as Map));
          }
          final instanceIds =
          instances.map((i) => i['linstanceid'] as String).toList();

          final enrolled = (await _db
              .from('lectureenrollment')
              .select('studentid')
              .eq('lectureofferingid', offeringId)) as List<dynamic>;
          final enrolledIds   = enrolled.map((e) => e['studentid'] as String).toList();
          final totalStudents = enrolledIds.length;

          if (totalStudents == 0 || instanceIds.isEmpty) continue;

          final attendanceRecords = (await _db
              .from('lectureattendance')
              .select('studentid, linstanceid')
              .inFilter('linstanceid', instanceIds)
              .eq('ispresent', true)) as List<dynamic>;

          final instancesWithScans = attendanceRecords
              .map((a) => a['linstanceid'] as String)
              .toSet();
          final scannedInstanceIds =
          instanceIds.where((iid) => instancesWithScans.contains(iid)).toList();

          if (scannedInstanceIds.isEmpty) continue;

          totalScannedSessions += scannedInstanceIds.length;
          final totalPossible  = totalStudents * scannedInstanceIds.length;
          final totalPresent   = attendanceRecords.length;
          overallPossibleAll += totalPossible;
          overallPresentAll += totalPresent;
          final attendanceRate =
          totalPossible > 0 ? (totalPresent / totalPossible) * 100 : 0.0;

          final lastScannedId = instanceIds.lastWhere(
                  (iid) => instancesWithScans.contains(iid),
              orElse: () => '');
          final presentToday = lastScannedId.isNotEmpty
              ? attendanceRecords
              .where((a) => a['linstanceid'] == lastScannedId)
              .length
              : 0;

          final grades = (await _db
              .from('evaluationsheet')
              .select('totalgrade, studentid')
              .eq('lectureofferingid', offeringId)
              .not('totalgrade', 'is', null)) as List<dynamic>;

          double avgGrade = 0;
          final Map<String, double> gradeByStudent = {};
          if (grades.isNotEmpty) {
            avgGrade = grades
                .map((g) => (g['totalgrade'] as num?)?.toDouble() ?? 0.0)
                .reduce((a, b) => a + b) /
                grades.length;
            for (final row in grades) {
              final sid = row['studentid'] as String?;
              final grade = (row['totalgrade'] as num?)?.toDouble();
              if (sid == null || grade == null) continue;
              final previous = gradeByStudent[sid];
              if (previous == null || grade > previous) {
                gradeByStudent[sid] = grade;
              }
            }
          }
          final letterGrade = _gradeToLetter(avgGrade);

          courseInsights.add(_CourseInsight(
            courseCode: courseCode, courseTitle: courseTitle,
            attendanceRate: attendanceRate, totalStudents: totalStudents,
            presentToday: presentToday, avgGrade: avgGrade,
            letterGrade: letterGrade,
          ));

          final Map<String, int> studentPresence = {};
          for (final r in attendanceRecords) {
            final sid = r['studentid'] as String;
            studentPresence[sid] = (studentPresence[sid] ?? 0) + 1;
          }

          final hasEnoughData = scannedInstanceIds.length >= 3;
          for (final sid in enrolledIds) {
            final present = studentPresence[sid] ?? 0;
            final rate    = (present / scannedInstanceIds.length) * 100;
            globalPresentByStudent[sid] =
                (globalPresentByStudent[sid] ?? 0) + present;
            globalPossibleByStudent[sid] =
                (globalPossibleByStudent[sid] ?? 0) + scannedInstanceIds.length;
            allStudentIds.add(sid);
            if (rate < 75 && hasEnoughData) {
              final grade = gradeByStudent[sid];
              atRiskStudents.add(_AtRiskStudent(
                  name: sid, studentId: sid,
                  attendanceRate: rate, currentGrade: grade,
                  courseName: courseTitle));
            }
          }

          final Map<String, int> presentByInstance = {};
          for (final record in attendanceRecords) {
            final iid = record['linstanceid'] as String?;
            if (iid == null) continue;
            presentByInstance[iid] = (presentByInstance[iid] ?? 0) + 1;
          }
          for (final inst in instances) {
            final week = (inst['weeknumber'] as num?)?.toInt() ?? 0;
            final iid = inst['linstanceid'] as String? ?? '';
            if (!instancesWithScans.contains(iid)) continue;
            final presentCount = presentByInstance[iid] ?? 0;
            addWeeklyAggregate(week, presentCount, totalStudents);
          }
        }
      }

      final overallRate = overallPossibleAll > 0
          ? (overallPresentAll / overallPossibleAll) * 100
          : 0.0;

      final studentsAbove90 = globalPossibleByStudent.entries
          .where((entry) {
            final sid = entry.key;
            final possible = entry.value;
            if (possible <= 0) return false;
            final present = globalPresentByStudent[sid] ?? 0;
            return (present / possible) >= 0.9;
          })
          .length;

      final sortedWeeks = weeklyAggregate.keys.toList()..sort();
      weeklyTrend = sortedWeeks.map((week) {
        final present = weeklyAggregate[week]![0];
        final total = weeklyAggregate[week]![1];
        final rate = total > 0 ? (present / total) * 100 : 0.0;
        return _WeeklyAttendanceTrend(weekNumber: week, rate: rate);
      }).toList();

      final Map<String, String> studentNames = {};
      if (allStudentIds.isNotEmpty) {
        final students = (await _db
            .from('student')
            .select('studentid, fullname')
            .inFilter('studentid', allStudentIds.toList())) as List<dynamic>;
        for (final row in students) {
          final id = row['studentid'] as String?;
          final name = row['fullname'] as String?;
          if (id == null || id.isEmpty) continue;
          studentNames[id] = (name == null || name.trim().isEmpty) ? id : name;
        }
      }

      String? bestCourse;
      if (courseInsights.any((c) => c.avgGrade > 0)) {
        final sorted = [...courseInsights]
          ..sort((a, b) => b.avgGrade.compareTo(a.avgGrade));
        bestCourse = sorted.first.courseTitle;
      }

      String? mostAttended;
      if (courseInsights.isNotEmpty) {
        final sorted = [...courseInsights]
          ..sort((a, b) => b.attendanceRate.compareTo(a.attendanceRate));
        mostAttended = sorted.first.courseTitle;
      }

      final Map<String, _AtRiskStudent> riskMap = {};
      for (final s in atRiskStudents) {
        final resolvedName = studentNames[s.studentId] ?? s.studentId;
        final resolved = _AtRiskStudent(
          name: resolvedName,
          studentId: s.studentId,
          attendanceRate: s.attendanceRate,
          currentGrade: s.currentGrade,
          courseName: s.courseName,
        );
        if (!riskMap.containsKey(s.studentId) ||
            resolved.attendanceRate < riskMap[s.studentId]!.attendanceRate) {
          riskMap[s.studentId] = resolved;
        }
      }
      final uniqueRisk = riskMap.values.toList()
        ..sort((a, b) => a.attendanceRate.compareTo(b.attendanceRate));

      final trendMaxWeek = weeklyTrend.isEmpty
          ? 0
          : weeklyTrend
              .map((w) => w.weekNumber)
              .reduce((a, b) => a > b ? a : b);
      if (detectedTotalWeeks == 0) {
        detectedTotalWeeks = trendMaxWeek;
      }
      if (detectedCurrentWeek == 0) {
        detectedCurrentWeek = trendMaxWeek;
      }
      final safeCurrentWeek =
          detectedCurrentWeek.clamp(0, detectedTotalWeeks == 0 ? detectedCurrentWeek : detectedTotalWeeks);
      final weeksLeft = detectedTotalWeeks > 0
          ? (detectedTotalWeeks - safeCurrentWeek).clamp(0, detectedTotalWeeks)
          : 0;

      final result = _DashboardInsights(
        courseInsights:            courseInsights,
        atRiskStudents:            uniqueRisk.take(5).toList(),
        weeklyTrend:               weeklyTrend,
        totalSessionsHeld:         totalScannedSessions,
        overallAttendanceRate:     overallRate,
        studentsAbove90Attendance: studentsAbove90,
        bestPerformingCourse:      bestCourse,
        mostAttendedCourse:        mostAttended,
        upcomingWeeksLeft:         weeksLeft,
        currentWeek:               safeCurrentWeek,
        totalWeeks:                detectedTotalWeeks,
      );

      // ── Persist to local cache so offline mode can use it ─────────────────
      unawaited(_insightsCache.cacheInsights(facultyId, result));

      return result;
    } catch (e, stackTrace) {
      debugPrint('💥 [DashboardInsights] FATAL ERROR: $e\n$stackTrace');
      return _empty();
    }
  }

  String _gradeToLetter(double grade) {
    if (grade >= 90) return 'A+';
    if (grade >= 85) return 'A';
    if (grade >= 80) return 'B+';
    if (grade >= 75) return 'B';
    if (grade >= 70) return 'C+';
    if (grade >= 65) return 'C';
    if (grade >= 60) return 'D+';
    if (grade >= 50) return 'D';
    return 'F';
  }

  _DashboardInsights _empty() => _DashboardInsights(
    courseInsights: [], atRiskStudents: [], weeklyTrend: [],
    totalSessionsHeld: 0, overallAttendanceRate: 0,
    studentsAbove90Attendance: 0, upcomingWeeksLeft: 0,
    currentWeek: 0, totalWeeks: 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class TeacherDashboardScreen extends StatefulWidget {
  final String facultyName;
  final String facultyId;
  final String role;

  const TeacherDashboardScreen({
    super.key,
    required this.facultyName,
    required this.facultyId,
    required this.role,
  });

  @override
  State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen>
    with SingleTickerProviderStateMixin {
  String _searchQuery = '';
  late AnimationController _animationController;
  late Animation<double>   _fadeAnimation;

  final StatisticsService    _statisticsService = StatisticsService();
  final OfflineCacheService   _cacheService      = OfflineCacheService();
  final _InsightsService      _insightsService   = _InsightsService();
  // Dedicated cache helper for insights
  final _InsightsCacheService _insightsCache     = _InsightsCacheService();

  String? _profileImageUrl;
  int     _activeSessions  = 0;
  int     _totalStudents   = 0;
  bool    _loadingStats    = true;
  bool    _isOffline       = false;
  bool    _usingCachedData = false;

  _DashboardInsights? _insights;
  bool                _loadingInsights    = true;
  // True when the displayed insights come from local cache (not a live fetch)
  bool                _insightsFromCache  = false;
  // Timestamp of the cached insights so we can show "as of …"
  DateTime?           _insightsCacheTime;

  StreamSubscription<bool>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation =
        CurvedAnimation(parent: _animationController, curve: Curves.easeOut);
    _animationController.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadDashboardData();
        _listenForConnectivityRestore();
      }
    });
  }

  void _listenForConnectivityRestore() {
    final connectivity = context.read<ConnectivityService_>();
    _connectivitySubscription =
        connectivity.connectionStatus.listen((isOnline) async {
          if (!mounted) return;
          if (isOnline && _isOffline) {
            unawaited(AttendanceSyncService().syncAllPendingSessions());
            await _loadDashboardData();
          }
          if (mounted) setState(() => _isOffline = !isOnline);
        });
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  // ── Master loader ──────────────────────────────────────────────────────────

  Future<void> _loadDashboardData() async {
    final connectivity = context.read<ConnectivityService_>();
    final hasInternet  = await connectivity.isConnected();
    if (!mounted) return;
    setState(() => _isOffline = !hasInternet);

    if (hasInternet) {
      await _loadOnlineData();
      _loadInsightsAsync();          // live fetch + cache update
    } else {
      await _loadOfflineData();
      await _loadCachedInsights();   // show previously cached insights
    }
  }

  bool _insightsCancelled = false;

  /// Live fetch of insights (online path). Result is written to cache inside
  /// [_InsightsService.fetchInsights].
  void _loadInsightsAsync() {
    _insightsCancelled = false;
    if (!mounted) return;
    setState(() {
      _loadingInsights   = true;
      _insightsFromCache = false;
    });
    _insightsService
        .fetchInsights(widget.facultyId, widget.role)
        .then((insights) {
      if (_insightsCancelled || !mounted) return;
      setState(() {
        _insights          = insights;
        _loadingInsights   = false;
        _insightsFromCache = false;
        _insightsCacheTime = null;
      });
    }).catchError((e) {
      if (_insightsCancelled || !mounted) return;
      // Live fetch failed even though we're nominally online — fall back to cache
      debugPrint('⚠️  [Insights] Live fetch error, falling back to cache: $e');
      _loadCachedInsights();
    });
  }

  /// Offline path: load insights that were saved during a previous online session.
  Future<void> _loadCachedInsights() async {
    if (!mounted) return;
    setState(() => _loadingInsights = true);
    try {
      final cached   = await _insightsCache.getCachedInsights(widget.facultyId);
      final cacheTime = await _insightsCache.getLastCacheTime(widget.facultyId);
      if (!mounted) return;
      setState(() {
        _insights          = cached;
        _insightsFromCache = cached != null;
        _insightsCacheTime = cacheTime;
        _loadingInsights   = false;
      });
      debugPrint(cached != null
          ? '📦 [Insights] Loaded from cache (saved $cacheTime)'
          : '📭 [Insights] No cached insights found');
    } catch (e) {
      debugPrint('❌ [Insights] Cache load error: $e');
      if (mounted) {
        setState(() {
          _loadingInsights   = false;
          _insightsFromCache = false;
        });
      }
    }
  }

  // ── Online / offline data loaders ─────────────────────────────────────────

  Future<void> _loadOnlineData() async {
    try {
      unawaited(AttendanceSyncService().syncAllPendingSessions());
      context
          .read<TeacherDashboardCubit>()
          .loadTodayCourses(widget.facultyId, widget.role);
      await _loadProfileAndStatistics();
      if (!mounted) return;
      setState(() => _usingCachedData = false);
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error loading online data: $e');
      await _loadOfflineData();
    }
  }

  Future<void> _loadOfflineData() async {
    try {
      await _cacheService.getCachedCourses(widget.facultyId);
      final cachedStats   = await _cacheService.getCachedStatistics(widget.facultyId);
      final cachedImage   = await _cacheService.getCachedProfileImage(widget.facultyId);
      if (mounted) {
        setState(() {
          if (cachedImage != null) _profileImageUrl = cachedImage;
          if (cachedStats != null) {
            _activeSessions = cachedStats['activeSessions'] ?? 0;
            _totalStudents  = cachedStats['totalStudents']  ?? 0;
          }
          _loadingStats    = false;
          _usingCachedData = true;
          _loadingInsights = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingStats    = false;
          _usingCachedData = false;
          _loadingInsights = false;
        });
      }
    }
  }

  Future<void> _loadProfileAndStatistics() async {
    try {
      final storageService = SupabaseStorageService();
      final imageUrl = await storageService.getProfileImageUrl(widget.facultyId);
      final stats =
      await _statisticsService.getAllStatistics(widget.facultyId, widget.role);
      if (mounted) {
        setState(() {
          _profileImageUrl = imageUrl;
          _activeSessions  = stats['activeSessions'] ?? 0;
          _totalStudents   = stats['totalStudents']  ?? 0;
          _loadingStats    = false;
        });
        unawaited(_cacheService
            .cacheProfileImage(widget.facultyId, imageUrl)
            .catchError((_) {}));
        unawaited(_cacheService
            .cacheStatistics(
              widget.facultyId,
              activeSessions: _activeSessions,
              totalStudents: _totalStudents,
            )
            .catchError((_) {}));
      }
    } catch (e) {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  // ── Profile image ──────────────────────────────────────────────────────────

  Widget _buildProfileImage(String imageUrl) {
    try {
      if (imageUrl.contains('base64,')) {
        final base64Data = imageUrl.split('base64,')[1];
        return Image.memory(base64Decode(base64Data),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
            const Icon(Icons.person_rounded, color: Colors.white, size: 26));
      } else {
        return Image.network(imageUrl,
            fit: BoxFit.cover,
            loadingBuilder: (_, child, progress) {
              if (progress == null) return child;
              return Center(
                child: CircularProgressIndicator(
                  value: progress.expectedTotalBytes != null
                      ? progress.cumulativeBytesLoaded /
                      progress.expectedTotalBytes!
                      : null,
                  strokeWidth: 2,
                  valueColor:
                  const AlwaysStoppedAnimation<Color>(_MTI.blue),
                ),
              );
            },
            errorBuilder: (_, __, ___) =>
            const Icon(Icons.person_rounded, color: _MTI.blue, size: 26));
      }
    } catch (_) {
      return const Icon(Icons.person_rounded, color: _MTI.blue, size: 26);
    }
  }

  Future<void> _cacheCourses(List<dynamic> courses) async {
    try {
      await _cacheService.cacheTodayCourses(widget.facultyId, courses);
    } catch (_) {}
  }

  // ─────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme       = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark      = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: const CustomAppBar(
        title: 'Dashboard',
        showBackButton: false,
      ),
      body: AnimatedGradientBackground(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: RefreshIndicator(
            color: _MTI.blue,
            backgroundColor: colorScheme.surface,
            onRefresh: _loadDashboardData,
            child: LayoutBuilder(
              builder: (context, constraints) => _buildResponsiveLayout(
                  context, constraints, colorScheme, isDark),
            ),
          ),
        ),
      ),
    );
  }

  // ignore: unused_element
  PreferredSizeWidget _buildAppBar(ColorScheme colorScheme, bool isDark) {
    return AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: 20,
      backgroundColor:
      isDark ? const Color(0xFF141928) : _MTI.pageBgLight,
      title: Row(
        children: [
          Container(
            width: 4, height: 26,
            decoration: BoxDecoration(
                color: _MTI.blue, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 12),
          Text('Dashboard',
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : _MTI.grayDark,
                  letterSpacing: -0.3)),
        ],
      ),
      actions: [
        IconButton(
          icon: Icon(
            isDark ? Icons.wb_sunny_rounded : Icons.dark_mode_rounded,
            color: _MTI.blue, size: 26,
          ),
          onPressed: () {},
        ),
        IconButton(
          icon: const Icon(Icons.logout_rounded, color: _MTI.orange, size: 26),
          onPressed: () {},
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0][0].toUpperCase();
    }
    return '?';
  }

  // ─────────────────────────────────────────────
  // RESPONSIVE LAYOUT
  // ─────────────────────────────────────────────

  Widget _buildResponsiveLayout(BuildContext context, BoxConstraints constraints,
      ColorScheme colorScheme, bool isDark) {
    final width             = constraints.maxWidth;
    final isDesktop         = width >= ResponsiveBreakpoints.desktop;
    final isTablet          = width >= ResponsiveBreakpoints.tablet && !isDesktop;
    final horizontalPadding = isDesktop ? 32.0 : isTablet ? 24.0 : 16.0;
    if (isDesktop) {
      return _buildDesktopLayout(colorScheme, isDark, horizontalPadding);
    }
    return _buildMobileTabletLayout(
        colorScheme, isDark, horizontalPadding, isTablet);
  }

  Widget _buildDesktopLayout(
      ColorScheme colorScheme, bool isDark, double horizontalPadding) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding:
      EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_isOffline)
              OfflineCachedBanner(
                  message: ErrorMessages.showingCachedData,
                  margin: const EdgeInsets.only(bottom: 16)),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  flex: 2,
                  child: Column(children: [
                    _buildHeroCard(context, colorScheme, isDark),
                    const SizedBox(height: 16),
                    if (_activeSessions > 0)
                      _buildLiveSessionBar(colorScheme, isDark),
                  ])),
              const SizedBox(width: 24),
              Expanded(
                  flex: 1,
                  child: BlocBuilder<TeacherDashboardCubit,
                      TeacherDashboardState>(
                    builder: (context, state) {
                      int courseCount = 0;
                      if (state is TeacherDashboardLoaded) {
                        courseCount = state.courses.length;
                        _cacheCourses(state.courses);
                      }
                      return _buildQuickStatsVertical(courseCount, isDark);
                    },
                  )),
            ]),
            const SizedBox(height: 28),
            Row(children: [
              Expanded(child: _buildSectionHeader(colorScheme, isDark)),
              const SizedBox(width: 16),
              SizedBox(
                  width: 400,
                  child: _buildSearchBar(colorScheme, isDark)),
            ]),
            const SizedBox(height: 20),
            _buildCoursesContent(colorScheme, isDark, crossAxisCount: 2),
            const SizedBox(height: 32),
            _buildInsightsSection(colorScheme, isDark),
          ]),
        ),
      ),
    );
  }

  Widget _buildMobileTabletLayout(ColorScheme colorScheme, bool isDark,
      double horizontalPadding, bool isTablet) {
    return BlocBuilder<TeacherDashboardCubit, TeacherDashboardState>(
      builder: (context, state) {
        if (state is TeacherDashboardLoading && !_usingCachedData) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(horizontalPadding),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isOffline)
                    OfflineCachedBanner(
                        message: ErrorMessages.showingCachedData,
                        margin: const EdgeInsets.only(bottom: 16)),
                  ShimmerSkeleton(child: const TeacherDashboardSkeleton()),
                ]),
          );
        }
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(horizontalPadding),
          child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_isOffline)
              OfflineCachedBanner(
                  message: ErrorMessages.showingCachedData,
                  margin: const EdgeInsets.only(bottom: 12)),
            _buildHeroCard(context, colorScheme, isDark),
            const SizedBox(height: 14),
            BlocBuilder<TeacherDashboardCubit, TeacherDashboardState>(
              buildWhen: (prev, curr) => prev != curr,
              builder: (context, state) {
                int courseCount = 0;
                if (state is TeacherDashboardLoaded) {
                  courseCount = state.courses.length;
                  _cacheCourses(state.courses);
                }
                return _buildQuickStats(courseCount, isDark,
                    isTablet: isTablet);
              },
            ),
            if (_activeSessions > 0) ...[
              const SizedBox(height: 14),
              _buildLiveSessionBar(colorScheme, isDark),
            ],
            const SizedBox(height: 20),
            _buildSectionHeader(colorScheme, isDark),
            const SizedBox(height: 12),
            _buildSearchBar(colorScheme, isDark),
            const SizedBox(height: 14),
            _buildCoursesContent(colorScheme, isDark,
                crossAxisCount: isTablet ? 2 : 1, isTablet: isTablet),
            const SizedBox(height: 32),
            _buildInsightsSection(colorScheme, isDark),
            const SizedBox(height: 24),
          ]),
        );
      },
    );
  }

  // ─────────────────────────────────────────────
  // HERO CARD
  // ─────────────────────────────────────────────

  Widget _buildHeroCard(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    final now         = DateTime.now();
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen  = screenWidth < 600;
    final isMediumScreen = screenWidth >= 600 && screenWidth < 900;

    final horizontalPadding =
    isSmallScreen ? 16.0 : (isMediumScreen ? 20.0 : 24.0);
    final verticalPadding =
    isSmallScreen ? 18.0 : (isMediumScreen ? 22.0 : 24.0);
    final avatarSize =
    isSmallScreen ? 52.0 : (isMediumScreen ? 60.0 : 64.0);
    final avatarBorderRadius =
    isSmallScreen ? 12.0 : (isMediumScreen ? 13.0 : 14.0);
    final fontSizeWelcome =
    isSmallScreen ? 12.0 : (isMediumScreen ? 13.0 : 14.0);
    final fontSizeName =
    isSmallScreen ? 18.0 : (isMediumScreen ? 19.0 : 20.0);
    final fontSizeInitials =
    isSmallScreen ? 18.0 : (isMediumScreen ? 20.0 : 22.0);
    final spacing  = isSmallScreen ? 12.0 : (isMediumScreen ? 14.0 : 16.0);
    final pillSpacing =
    isSmallScreen ? 8.0 : (isMediumScreen ? 10.0 : 12.0);
    final bottomSpacing =
    isSmallScreen ? 16.0 : (isMediumScreen ? 18.0 : 20.0);

    final shadowOpacity = isDark ? 0.5 : 0.35;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding, vertical: verticalPadding),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_MTI.blue, _MTI.blueDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(
            isSmallScreen ? 18 : (isMediumScreen ? 20 : 22)),
        boxShadow: [
          BoxShadow(
            color: _MTI.blueDark.withOpacity(shadowOpacity),
            blurRadius:
            isSmallScreen ? 12 : (isMediumScreen ? 15 : 18),
            offset: Offset(
                0, isSmallScreen ? 4 : (isMediumScreen ? 5 : 6)),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: avatarSize, height: avatarSize,
                    decoration: BoxDecoration(
                      borderRadius:
                      BorderRadius.circular(avatarBorderRadius),
                      border: Border.all(
                          color: Colors.white.withOpacity(0.4),
                          width: isSmallScreen ? 1.5 : 2),
                      color: Colors.white.withOpacity(0.15),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                          avatarBorderRadius - 2),
                      child: _profileImageUrl != null &&
                          _profileImageUrl!.isNotEmpty
                          ? _buildProfileImage(_profileImageUrl!)
                          : Center(
                        child: Text(
                          _getInitials(widget.facultyName),
                          style: TextStyle(
                              fontSize: fontSizeInitials,
                              fontWeight: FontWeight.w700,
                              color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: spacing),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Welcome back,',
                            style: TextStyle(
                                fontSize: fontSizeWelcome,
                                color: Colors.white70,
                                fontWeight: FontWeight.w400)),
                        SizedBox(height: isSmallScreen ? 2 : 3),
                        Text(
                          widget.facultyName,
                          style: TextStyle(
                              fontSize: fontSizeName,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.3),
                          overflow: TextOverflow.ellipsis,
                          maxLines: isSmallScreen ? 1 : 2,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: bottomSpacing),
              Wrap(
                spacing: pillSpacing,
                runSpacing: pillSpacing,
                children: [
                  _buildHeroPill(
                      icon: Icons.calendar_today_rounded,
                      label: DateFormat('EEE, MMM d').format(now),
                      isSmallScreen: isSmallScreen),
                  _buildHeroPill(
                      icon: Icons.access_time_rounded,
                      label: DateFormat('h:mm a').format(now),
                      isSmallScreen: isSmallScreen),
                  if (_isOffline)
                    _buildHeroPill(
                      icon: Icons.cloud_off_rounded,
                      label: 'Offline',
                      textColor: const Color(0xFFFFD580),
                      borderColor:
                      const Color(0xFFFFD580).withOpacity(0.5),
                      isSmallScreen: isSmallScreen,
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeroPill({
    required IconData icon,
    required String label,
    Color? textColor,
    Color? borderColor,
    required bool isSmallScreen,
  }) {
    final fontSize    = isSmallScreen ? 11.0 : 12.0;
    final iconSize    = isSmallScreen ? 14.0 : 16.0;
    final padding     = isSmallScreen
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 8);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(isSmallScreen ? 20 : 24),
        border: borderColor != null
            ? Border.all(color: borderColor, width: 1)
            : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: iconSize, color: textColor ?? Colors.white70),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(
                fontSize: fontSize,
                color: textColor ?? Colors.white,
                fontWeight: FontWeight.w500)),
      ]),
    );
  }

  // ─────────────────────────────────────────────
  // LIVE SESSION BAR
  // ─────────────────────────────────────────────

  Widget _buildLiveSessionBar(ColorScheme colorScheme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? _MTI.successBg.withOpacity(0.15) : _MTI.successBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _MTI.successBorder),
      ),
      child: Row(children: [
        Container(width: 8, height: 8,
            decoration: const BoxDecoration(
                color: _MTI.success, shape: BoxShape.circle)),
        const SizedBox(width: 10),
        Expanded(
          child:
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Session is live',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _MTI.success)),
            Text(
                '$_activeSessions active session${_activeSessions > 1 ? 's' : ''} running',
                style:
                const TextStyle(fontSize: 11, color: _MTI.success)),
          ]),
        ),
        Container(
          padding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              color: _MTI.success,
              borderRadius: BorderRadius.circular(20)),
          child: Text('Live · $_activeSessions',
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
        ),
      ]),
    );
  }

  // ─────────────────────────────────────────────
  // QUICK STATS
  // ─────────────────────────────────────────────

  Widget _buildQuickStats(int todayLectures, bool isDark,
      {bool isTablet = false}) {
    final isTA = widget.role == 'teacher_assistant';
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: _buildBigStatCard(
              icon: Icons.calendar_month_rounded,
              value: _loadingStats ? '--' : '$todayLectures',
              label: isTA ? "Today's\nSections" : "Today's\nLectures",
              iconColor: _Palette.green,
              iconBg: _Palette.greenBg,
              valueColor: _Palette.green,
              isDark: isDark)),
      const SizedBox(width: 12),
      Expanded(
          child: _buildBigStatCard(
              icon: Icons.qr_code_scanner_rounded,
              value: _loadingStats ? '--' : '$_activeSessions',
              label: 'Active\nSessions',
              iconColor: _Palette.cyan,
              iconBg: _Palette.cyanBg,
              valueColor: _Palette.cyan,
              isDark: isDark)),
      const SizedBox(width: 12),
      Expanded(
          child: _buildBigStatCard(
              icon: Icons.groups_rounded,
              value: _loadingStats ? '--' : '$_totalStudents',
              label: 'Students',
              iconColor: _Palette.purple,
              iconBg: _Palette.purpleBg,
              valueColor: _Palette.purple,
              isDark: isDark)),
    ]);
  }

  Widget _buildBigStatCard({
    required IconData icon,
    required String value,
    required String label,
    required Color iconColor,
    required Color iconBg,
    required Color valueColor,
    required bool isDark,
  }) {
    return Container(
      height: 178,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: isDark
            ? iconColor.withOpacity(0.08)
            : iconBg.withOpacity(0.5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: isDark ? iconColor.withOpacity(0.2) : iconBg),
        boxShadow: [
          BoxShadow(
            color: _MTI.blue.withOpacity(isDark ? 0.06 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52, height: 52,
              decoration: BoxDecoration(
                  color: isDark
                      ? iconColor.withOpacity(0.18)
                      : iconBg,
                  shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 26),
            ),
            const SizedBox(height: 14),
            Text(value,
                style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                    color: valueColor,
                    height: 1.0)),
            const SizedBox(height: 6),
            SizedBox(
              height: 40,
              child: Center(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white54 : _MTI.gray,
                    height: 1.3,
                  ),
                ),
              ),
            ),
          ]),
    );
  }

  Widget _buildQuickStatsVertical(int todayLectures, bool isDark) {
    final isTA = widget.role == 'teacher_assistant';
    return Column(children: [
      _buildBigStatCard(
          icon: Icons.calendar_month_rounded,
          value: _loadingStats ? '--' : '$todayLectures',
          label: isTA ? "Today's Sections" : "Today's Lectures",
          iconColor: _Palette.green,
          iconBg: _Palette.greenBg,
          valueColor: _Palette.green,
          isDark: isDark),
      const SizedBox(height: 12),
      _buildBigStatCard(
          icon: Icons.qr_code_scanner_rounded,
          value: _loadingStats ? '--' : '$_activeSessions',
          label: 'Active Sessions',
          iconColor: _Palette.cyan,
          iconBg: _Palette.cyanBg,
          valueColor: _Palette.cyan,
          isDark: isDark),
      const SizedBox(height: 12),
      _buildBigStatCard(
          icon: Icons.groups_rounded,
          value: _loadingStats ? '--' : '$_totalStudents',
          label: 'Students',
          iconColor: _Palette.purple,
          iconBg: _Palette.purpleBg,
          valueColor: _Palette.purple,
          isDark: isDark),
    ]);
  }

  // ─────────────────────────────────────────────
  // SECTION HEADER
  // ─────────────────────────────────────────────

  Widget _buildSectionHeader(ColorScheme colorScheme, bool isDark) {
    final isTA = widget.role == 'teacher_assistant';
    return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            Container(
              width: 4, height: 18,
              decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [_MTI.blue, _MTI.blueDark],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter),
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 10),
            Text(isTA ? 'Today\'s Sections' : 'Today\'s Lectures',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : _MTI.grayDark,
                    letterSpacing: -0.2)),
          ]),
          InkWell(
            onTap: _loadDashboardData,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: isDark ? _MTI.darkCard : _MTI.blueLight.withOpacity(0.65),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: isDark
                          ? _MTI.darkBorder
                          : _MTI.blue.withOpacity(0.2))),
              child: const Icon(Icons.refresh_rounded,
                  color: _MTI.blue, size: 18),
            ),
          ),
        ]);
  }

  // ─────────────────────────────────────────────
  // SEARCH BAR
  // ─────────────────────────────────────────────

  Widget _buildSearchBar(ColorScheme colorScheme, bool isDark) {
    return TextField(
      decoration: InputDecoration(
        prefixIcon: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(Icons.search_rounded,
                color: _MTI.gray, size: 20)),
        hintText: widget.role == 'teacher_assistant'
            ? 'Search sections...'
            : 'Search courses...',
        hintStyle:
        const TextStyle(color: _MTI.gray, fontSize: 13),
        filled: true,
        fillColor: isDark ? colorScheme.surface : _MTI.grayLight,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(
                color: colorScheme.outline.withOpacity(0.2))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(
                color: colorScheme.outline.withOpacity(0.2))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
                color: _MTI.blue, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 16, vertical: 13),
      ),
      style: TextStyle(
          color: isDark ? Colors.white : _MTI.grayDark,
          fontSize: 13),
      onChanged: (value) =>
          setState(() => _searchQuery = value),
    );
  }

  // ─────────────────────────────────────────────
  // COURSE CARD
  // ─────────────────────────────────────────────

  Widget _buildCourseCardNew({
    required String offeringId,
    required String courseTitle,
    required String courseCode,
    required String schedule,
    required int index,
    required ColorScheme colorScheme,
    required bool isDark,
    bool isGrid = false,
  }) {
    final accent     = _accentForIndex(index);
    final cardBg     = colorScheme.surface;
    final cardBorder = colorScheme.outline.withOpacity(isDark ? 0.28 : 0.18);
    final isExpired = _isScheduleExpired(schedule);

    return Container(
      margin: isGrid
          ? EdgeInsets.zero
          : const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cardBorder),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.12 : 0.06),
                blurRadius: 10,
                offset: const Offset(0, 3))
          ]),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            if (isExpired) {
              _openAttendanceRecords();
              return;
            }
            _showSessionConfigDialog(
              context,
              offeringId,
              courseTitle,
              courseCode,
            );
          },
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Opacity(
              opacity: isExpired ? 0.5 : 1.0,
              child: isGrid
                  ? _buildCardContentVertical(
                      courseTitle: courseTitle,
                      courseCode: courseCode,
                      schedule: schedule,
                      accent: accent,
                      colorScheme: colorScheme,
                      isDark: isDark,
                      isExpired: isExpired,
                    )
                  : _buildCardContentHorizontal(
                      courseTitle: courseTitle,
                      courseCode: courseCode,
                      schedule: schedule,
                      accent: accent,
                      colorScheme: colorScheme,
                      isDark: isDark,
                      isExpired: isExpired,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardContentHorizontal({
    required String courseTitle,
    required String courseCode,
    required String schedule,
    required _CourseAccent accent,
    required ColorScheme colorScheme,
    required bool isDark,
    required bool isExpired,
  }) {
    return Row(children: [
      Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
              color: isDark
                  ? accent.iconColor.withOpacity(0.15)
                  : accent.iconBg,
              borderRadius: BorderRadius.circular(12)),
          child: Icon(Icons.menu_book_rounded,
              color: accent.iconColor, size: 22)),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(courseTitle,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : _MTI.grayDark,
                      letterSpacing: -0.2),
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 5),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                      color: isDark
                          ? accent.iconColor.withOpacity(0.15)
                          : accent.codeBg,
                      borderRadius: BorderRadius.circular(5)),
                  child: Text(courseCode,
                      style: TextStyle(
                          color: isDark
                              ? accent.iconColor
                              : accent.codeText,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(children: [
                    const Icon(Icons.schedule_rounded,
                        size: 12, color: _MTI.gray),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(schedule,
                          style: const TextStyle(
                              color: _MTI.gray, fontSize: 11),
                          overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                ),
              ]),
            ]),
      ),
      const SizedBox(width: 12),
      Container(
        width: 38, height: 38,
        decoration: BoxDecoration(
            color: isExpired
                ? _MTI.gray
                : (_isOffline ? _MTI.orange : accent.qrBg),
            borderRadius: BorderRadius.circular(10)),
        child: Icon(
            isExpired ? Icons.history_rounded : Icons.qr_code_2_rounded,
            color: Colors.white,
            size: 20),
      ),
    ]);
  }

  Widget _buildCardContentVertical({
    required String courseTitle,
    required String courseCode,
    required String schedule,
    required _CourseAccent accent,
    required ColorScheme colorScheme,
    required bool isDark,
    required bool isExpired,
  }) {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(
                        color: isDark
                            ? accent.iconColor.withOpacity(0.15)
                            : accent.iconBg,
                        borderRadius: BorderRadius.circular(10)),
                    child: Icon(Icons.menu_book_rounded,
                        color: accent.iconColor, size: 20)),
                Container(
                    width: 34, height: 34,
                    decoration: BoxDecoration(
                        color: isExpired
                            ? _MTI.gray
                            : (_isOffline ? _MTI.orange : accent.qrBg),
                        borderRadius: BorderRadius.circular(9)),
                    child: Icon(
                        isExpired ? Icons.history_rounded : Icons.qr_code_2_rounded,
                        color: Colors.white,
                        size: 18)),
              ]),
          const SizedBox(height: 14),
          Text(courseTitle,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : _MTI.grayDark,
                  letterSpacing: -0.2),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
                color: isDark
                    ? accent.iconColor.withOpacity(0.15)
                    : accent.codeBg,
                borderRadius: BorderRadius.circular(5)),
            child: Text(courseCode,
                style: TextStyle(
                    color: isDark
                        ? accent.iconColor
                        : accent.codeText,
                    fontSize: 11,
                    fontWeight: FontWeight.w700)),
          ),
          const Spacer(),
          Row(children: [
            const Icon(Icons.schedule_rounded,
                size: 12, color: _MTI.gray),
            const SizedBox(width: 3),
            Expanded(
              child: Text(schedule,
                  style: const TextStyle(
                      color: _MTI.gray, fontSize: 11),
                  overflow: TextOverflow.ellipsis),
            ),
          ]),
        ]);
  }

  void _openAttendanceRecords() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PastLecturesScreen(
          facultyId: widget.facultyId,
          facultyName: widget.facultyName,
          role: widget.role,
        ),
      ),
    );
    showTeacherStyleSnackBar(
      context,
      'Session ended? You can export attendance any time from Attendance Records.',
      isError: false,
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INSIGHTS SECTION
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildInsightsSection(ColorScheme colorScheme, bool isDark) {
    // When offline AND no cached insights exist at all → hide the section
    // entirely so we don't show an empty placeholder.
    // When offline but cached insights ARE available → show them with a banner.
    final hasAnything = _insights != null &&
        (_insights!.courseInsights.isNotEmpty ||
            _insights!.atRiskStudents.isNotEmpty);

    if (_isOffline && !hasAnything && !_loadingInsights) {
      return _buildInsightsOfflinePlaceholder(colorScheme, isDark);
    }

    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInsightsSectionTitle('Teaching Insights', colorScheme, isDark),
          const SizedBox(height: 16),

          // ── Offline cached-insights notice ──────────────────────────────────
          if (_insightsFromCache) ...[
            _buildInsightsCachedBanner(isDark),
            const SizedBox(height: 14),
          ],

          if (_loadingInsights)
            _buildInsightsSkeleton(isDark)
          else if (!hasAnything)
            _buildNoInsightsPlaceholder(colorScheme, isDark)
          else ...[
              _buildMotivationBanner(colorScheme, isDark),
              const SizedBox(height: 16),
              _buildInsightMetricsRow(colorScheme, isDark),
              const SizedBox(height: 20),
              if (_insights!.courseInsights.isNotEmpty) ...[
                _buildInsightSubTitle(
                    'Course Performance', colorScheme, isDark),
                const SizedBox(height: 12),
                _buildCoursePerformanceCards(colorScheme, isDark),
                const SizedBox(height: 20),
              ],
              if (_insights!.weeklyTrend.length > 1) ...[
                _buildInsightSubTitle(
                    'Attendance Trend', colorScheme, isDark),
                const SizedBox(height: 12),
                _buildAttendanceTrendChart(colorScheme, isDark),
                const SizedBox(height: 20),
              ],
              if (_insights!.atRiskStudents.isNotEmpty) ...[
                _buildInsightSubTitle(
                    'Students Needing Attention', colorScheme, isDark),
                const SizedBox(height: 12),
                _buildAtRiskStudentsList(colorScheme, isDark),
                const SizedBox(height: 20),
              ],
              _buildSemesterCountdown(colorScheme, isDark),
            ],
        ]);
  }

  // ── Offline placeholder shown when there is NO cached data at all ──────────

  Widget _buildInsightsOfflinePlaceholder(
      ColorScheme colorScheme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark
            ? _MTI.darkCard
            : _Palette.cyanBg.withOpacity(0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isDark
                ? _MTI.darkBorder
                : _Palette.cyan.withOpacity(0.3)),
      ),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: isDark
                  ? _Palette.cyan.withOpacity(0.12)
                  : _Palette.cyanBg,
              shape: BoxShape.circle),
          child: const Icon(Icons.cloud_off_rounded,
              size: 32, color: _Palette.cyan),
        ),
        const SizedBox(height: 14),
        Text('Teaching Insights',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : _MTI.grayDark)),
        const SizedBox(height: 6),
        const Text(
          'Insights are not available offline.\n'
              'Connect to the internet to load your teaching analytics.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _MTI.gray, height: 1.5),
        ),
      ]),
    );
  }

  // ── Small amber banner shown when insights come from the local cache ───────

  Widget _buildInsightsCachedBanner(bool isDark) {
    // Format the cache timestamp if available
    String timeLabel = 'previously';
    if (_insightsCacheTime != null) {
      final diff = DateTime.now().difference(_insightsCacheTime!);
      if (diff.inMinutes < 60) {
        timeLabel = '${diff.inMinutes} min ago';
      } else if (diff.inHours < 24) {
        timeLabel = '${diff.inHours}h ago';
      } else {
        timeLabel = DateFormat('MMM d, h:mm a').format(_insightsCacheTime!);
      }
    }

    return Container(
      width: double.infinity,
      padding:
      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? _MTI.warningBg.withOpacity(0.12)
            : _MTI.warningBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _MTI.orangeMid),
      ),
      child: Row(children: [
        const Icon(Icons.history_rounded,
            color: _MTI.orange, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Showing cached insights from $timeLabel. '
                'Connect to the internet to refresh.',
            style: const TextStyle(
                fontSize: 12,
                color: _MTI.warning,
                height: 1.4),
          ),
        ),
      ]),
    );
  }

  // ── Section title ──────────────────────────────────────────────────────────

  Widget _buildInsightsSectionTitle(
      String title, ColorScheme colorScheme, bool isDark) {
    return Row(children: [
      Column(children: [
        Container(
            width: 4, height: 10,
            decoration: BoxDecoration(
                color: _MTI.blue,
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(2)))),
        Container(
            width: 4, height: 5,
            decoration:
            const BoxDecoration(color: _MTI.blue)),
        Container(
            width: 4, height: 5,
            decoration: BoxDecoration(
                color: _MTI.blueDark,
                borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(2)))),
      ]),
      const SizedBox(width: 10),
      Text(title,
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : _MTI.grayDark,
              letterSpacing: -0.3)),
    ]);
  }

  Widget _buildInsightSubTitle(
      String title, ColorScheme colorScheme, bool isDark) {
    return Row(children: [
      Container(
          width: 3, height: 14,
          decoration: BoxDecoration(
              color: _MTI.blue,
              borderRadius: BorderRadius.circular(2))),
      const SizedBox(width: 8),
      Text(title,
          style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : _MTI.gray,
              letterSpacing: -0.2)),
    ]);
  }

  // ── Motivation banner ──────────────────────────────────────────────────────

  Widget _buildMotivationBanner(ColorScheme colorScheme, bool isDark) {
    final rate = _insights!.overallAttendanceRate;
    String emoji, message, subMessage;
    Color bg, border, textColor;

    if (rate >= 85) {
      emoji      = '🌟';
      message    = 'Outstanding! Your students love your class!';
      subMessage =
      '${rate.toStringAsFixed(0)}% average attendance across all courses';
      bg        = isDark
          ? _Palette.greenBg.withOpacity(0.12)
          : _Palette.greenBg;
      border    = _Palette.green.withOpacity(0.35);
      textColor = _Palette.green;
    } else if (rate >= 70) {
      emoji      = '👍';
      message    = 'Good engagement! Keep up the great work.';
      subMessage =
      '${rate.toStringAsFixed(0)}% average attendance — above average!';
      bg        = isDark
          ? _Palette.cyanBg.withOpacity(0.12)
          : _Palette.cyanBg;
      border    = _Palette.cyan.withOpacity(0.35);
      textColor = _Palette.cyan;
    } else if (rate > 0) {
      emoji      = ' ';
      message    = 'Let\'s boost attendance together!';
      subMessage =
      '${rate.toStringAsFixed(0)}% average — some courses need attention';
      bg        = isDark
          ? _Palette.purpleBg.withOpacity(0.12)
          : _Palette.purpleBg;
      border    = _Palette.purple.withOpacity(0.35);
      textColor = _Palette.purple;
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border, width: 1.5)),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 28)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: textColor)),
                const SizedBox(height: 3),
                Text(subMessage,
                    style: TextStyle(
                        fontSize: 12,
                        color:
                        isDark ? Colors.white54 : _MTI.gray)),
              ]),
        ),
      ]),
    );
  }

  // ── 3 metric cards ─────────────────────────────────────────────────────────

  Widget _buildInsightMetricsRow(
      ColorScheme colorScheme, bool isDark) {
    final ins = _insights!;
    return Row(children: [
      Expanded(
          child: _buildInsightMetricCard(
              icon: Icons.how_to_reg_rounded,
              value:
              '${ins.overallAttendanceRate.toStringAsFixed(0)}%',
              label: 'Overall\nAttendance',
              iconColor: _Palette.green,
              iconBg: _Palette.greenBg,
              isDark: isDark)),
      const SizedBox(width: 10),
      Expanded(
          child: _buildInsightMetricCard(
              icon: Icons.workspace_premium_rounded,
              value: '${ins.studentsAbove90Attendance}',
              label: 'Students\n≥90% Attend.',
              iconColor: _Palette.cyan,
              iconBg: _Palette.cyanBg,
              isDark: isDark)),
      const SizedBox(width: 10),
      Expanded(
          child: _buildInsightMetricCard(
              icon: Icons.event_note_rounded,
              value: '${ins.totalSessionsHeld}',
              label: 'Sessions\nHeld',
              iconColor: _Palette.purple,
              iconBg: _Palette.purpleBg,
              isDark: isDark)),
    ]);
  }

  Widget _buildInsightMetricCard({
    required IconData icon,
    required String value,
    required String label,
    required Color iconColor,
    required Color iconBg,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? iconColor.withOpacity(0.08)
            : iconBg.withOpacity(0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isDark ? iconColor.withOpacity(0.2) : iconBg),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.10 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                  color: isDark
                      ? iconColor.withOpacity(0.18)
                      : iconBg,
                  shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(height: 10),
            Text(value,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: iconColor,
                    height: 1.1)),
            const SizedBox(height: 3),
            Text(label,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                    color: isDark
                        ? Colors.white38
                        : _MTI.gray)),
          ]),
    );
  }

  // ── Course performance cards ───────────────────────────────────────────────

  Widget _buildCoursePerformanceCards(
      ColorScheme colorScheme, bool isDark) {
    final barColors = [
      _Palette.green,
      _Palette.cyan,
      _Palette.purple
    ];

    return Column(
      children:
      _insights!.courseInsights.asMap().entries.map((entry) {
        final idx      = entry.key;
        final ci       = entry.value;
        final accent   = _accentForIndex(idx);
        final barColor = barColors[idx % barColors.length];

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: isDark ? _MTI.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: isDark
                      ? _MTI.darkBorder
                      : _MTI.grayBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDark ? 0.10 : 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: isDark
                            ? accent.iconColor.withOpacity(0.15)
                            : accent.iconBg,
                        borderRadius:
                        BorderRadius.circular(10)),
                    child: Icon(Icons.menu_book_rounded,
                        color: accent.iconColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment:
                        CrossAxisAlignment.start,
                        children: [
                          Text(ci.courseTitle,
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: isDark
                                      ? Colors.white
                                      : _MTI.grayDark),
                              overflow:
                              TextOverflow.ellipsis),
                          const SizedBox(height: 3),
                          Container(
                            padding:
                            const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2),
                            decoration: BoxDecoration(
                                color: isDark
                                    ? accent.iconColor
                                    .withOpacity(0.15)
                                    : accent.codeBg,
                                borderRadius:
                                BorderRadius.circular(5)),
                            child: Text(ci.courseCode,
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight:
                                    FontWeight.w700,
                                    color: isDark
                                        ? accent.iconColor
                                        : accent.codeText)),
                          ),
                        ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                        color: barColor.withOpacity(0.12),
                        borderRadius:
                        BorderRadius.circular(10),
                        border: Border.all(
                            color:
                            barColor.withOpacity(0.35))),
                    child: Text(ci.letterGrade,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: barColor)),
                  ),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment:
                        CrossAxisAlignment.start,
                        children: [
                          Row(
                              mainAxisAlignment:
                              MainAxisAlignment
                                  .spaceBetween,
                              children: [
                                const Text('Attendance',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: _MTI.gray)),
                                Text(
                                    '${ci.attendanceRate.toStringAsFixed(0)}%',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight:
                                        FontWeight.w700,
                                        color: barColor)),
                              ]),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius:
                            BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                                value:
                                ci.attendanceRate / 100,
                                minHeight: 6,
                                backgroundColor: isDark
                                    ? _MTI.darkBorder
                                    : _MTI.grayBorder,
                                valueColor:
                                AlwaysStoppedAnimation<
                                    Color>(barColor)),
                          ),
                        ]),
                  ),
                  const SizedBox(width: 16),
                  Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.end,
                      children: [
                        Text('${ci.totalStudents} students',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : _MTI.grayDark)),
                        Text(
                            'avg ${ci.avgGrade.toStringAsFixed(1)} pts',
                            style: const TextStyle(
                                fontSize: 10,
                                color: _MTI.gray)),
                      ]),
                ]),
              ]),
        );
      }).toList(),
    );
  }

  // ── Attendance trend chart ─────────────────────────────────────────────────

  Widget _buildAttendanceTrendChart(
      ColorScheme colorScheme, bool isDark) {
    final trend   = _insights!.weeklyTrend;
    final maxRate = trend
        .map((t) => t.rate)
        .reduce((a, b) => a > b ? a : b);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: isDark ? _MTI.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: isDark
                  ? _MTI.darkBorder
                  : _MTI.grayBorder)),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              _legendDot(_Palette.green),
              const SizedBox(width: 4),
              Text('≥85%',
                  style: TextStyle(
                      fontSize: 10,
                      color:
                      isDark ? Colors.white54 : _MTI.gray)),
              const SizedBox(width: 10),
              _legendDot(_Palette.cyan),
              const SizedBox(width: 4),
              Text('70–84%',
                  style: TextStyle(
                      fontSize: 10,
                      color:
                      isDark ? Colors.white54 : _MTI.gray)),
              const SizedBox(width: 10),
              _legendDot(_Palette.purple),
              const SizedBox(width: 4),
              Text('<70%',
                  style: TextStyle(
                      fontSize: 10,
                      color:
                      isDark ? Colors.white54 : _MTI.gray)),
            ]),
            const SizedBox(height: 14),
            Container(
              height: 118,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? _MTI.darkSurface.withOpacity(0.35) : _MTI.grayLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: trend.map((week) {
                  // Use local max to keep very small values still readable.
                  final normalised =
                      maxRate > 0 ? (week.rate / maxRate) : 0.0;
                  Color barColor = week.rate >= 85
                      ? _Palette.green
                      : week.rate >= 70
                          ? _Palette.cyan
                          : _Palette.purple;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                                '${week.rate.toStringAsFixed(0)}%',
                                style: TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w700,
                                    color: barColor),
                                overflow: TextOverflow.visible),
                            const SizedBox(height: 3),
                            Flexible(
                              child: AnimatedContainer(
                                duration: Duration(
                                    milliseconds: 400 +
                                        trend.indexOf(week) * 60),
                                curve: Curves.easeOut,
                                height: (normalised * 78)
                                    .clamp(8.0, 78.0),
                                decoration: BoxDecoration(
                                  color: barColor,
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text('W${week.weekNumber}',
                                style: const TextStyle(
                                    fontSize: 9,
                                    color: _MTI.gray)),
                          ]),
                    ),
                  );
                }).toList(),
              ),
            ),
          ]),
    );
  }

  Widget _legendDot(Color color) => Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
          color: color, shape: BoxShape.circle));

  // ── At-risk students list ──────────────────────────────────────────────────

  Widget _buildAtRiskStudentsList(
      ColorScheme colorScheme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
          color: isDark ? _MTI.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color:
              isDark ? _MTI.darkBorder : _MTI.grayBorder)),
      child: Column(
        children: _insights!.atRiskStudents
            .asMap()
            .entries
            .map((entry) {
          final idx     = entry.key;
          final student = entry.value;
          final isLast  =
              idx == _insights!.atRiskStudents.length - 1;
          final rate    = student.attendanceRate;

          Color riskColor;
          String riskLabel;
          if (rate < 50) {
            riskColor = _Palette.purple;
            riskLabel = 'Critical';
          } else if (rate < 65) {
            riskColor = _Palette.cyan;
            riskLabel = 'High Risk';
          } else {
            riskColor = _Palette.green;
            riskLabel = 'At Risk';
          }

          return Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 12),
              child: Row(children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                      color: riskColor.withOpacity(0.12),
                      borderRadius:
                      BorderRadius.circular(10)),
                  child: Center(
                    child: Text(
                      student.name.isNotEmpty
                          ? student.name[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: riskColor,
                          fontSize: 15),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Text(student.name,
                            style: TextStyle(
                                fontWeight:
                                FontWeight.w600,
                                fontSize: 13,
                                color: isDark
                                    ? Colors.white
                                    : _MTI.grayDark),
                            overflow:
                            TextOverflow.ellipsis),
                        Text(student.courseName,
                            style: const TextStyle(
                                fontSize: 11,
                                color: _MTI.gray),
                            overflow:
                            TextOverflow.ellipsis),
                      ]),
                ),
                const SizedBox(width: 8),
                Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding:
                        const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3),
                        decoration: BoxDecoration(
                            color: riskColor
                                .withOpacity(0.12),
                            borderRadius:
                            BorderRadius.circular(8)),
                        child: Text(riskLabel,
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight:
                                FontWeight.w700,
                                color: riskColor)),
                      ),
                      const SizedBox(height: 3),
                      Text(
                          '${rate.toStringAsFixed(0)}% attended',
                          style: const TextStyle(
                              fontSize: 10,
                              color: _MTI.gray)),
                    ]),
              ]),
            ),
            if (!isLast)
              Divider(
                  height: 1,
                  color: isDark
                      ? _MTI.darkBorder
                      : _MTI.grayBorder,
                  indent: 16),
          ]);
        }).toList(),
      ),
    );
  }

  // ── Semester countdown ─────────────────────────────────────────────────────

  Widget _buildSemesterCountdown(
      ColorScheme colorScheme, bool isDark) {
    final weeksLeft   = _insights!.upcomingWeeksLeft;
    final totalWeeks  = _insights!.totalWeeks;
    final currentWeek = _insights!.currentWeek;
    final safeTotal = totalWeeks <= 0 ? 1 : totalWeeks;
    final safeCurrent = currentWeek.clamp(0, safeTotal);
    final progress    = safeCurrent / safeTotal;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
            _Palette.green.withOpacity(0.12),
            _Palette.purple.withOpacity(0.08)
          ]
              : [_Palette.greenBg, _Palette.cyanBg.withOpacity(0.9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: _Palette.green.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? 0.12 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                    color: _Palette.green.withOpacity(0.15),
                    shape: BoxShape.circle),
                child: const Icon(
                    Icons.hourglass_bottom_rounded,
                    color: _Palette.green,
                    size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment:
                    CrossAxisAlignment.start,
                    children: [
                      Text('Semester Countdown',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: isDark
                                  ? Colors.white
                                  : _MTI.grayDark)),
                      Text(
                          '$weeksLeft week${weeksLeft != 1 ? 's' : ''} remaining · Spring ${DateTime.now().year}',
                          style: const TextStyle(
                              fontSize: 12,
                              color: _MTI.gray)),
                    ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                    color: _MTI.blue,
                    borderRadius:
                    BorderRadius.circular(12)),
                child: Text('Week $currentWeek',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: Colors.white)),
              ),
            ]),
            const SizedBox(height: 16),
            Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: isDark
                        ? _MTI.darkBorder
                        : _Palette.greenBg,
                    valueColor:
                    const AlwaysStoppedAnimation<Color>(
                        _Palette.green)),
              ),
              Positioned(
                right: 0, top: -2,
                child: Container(
                    width: 12, height: 12,
                    decoration: const BoxDecoration(
                        color: _Palette.purple,
                        shape: BoxShape.circle)),
              ),
            ]),
            const SizedBox(height: 10),
            Row(
                mainAxisAlignment:
                MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Week 1',
                      style: TextStyle(
                          fontSize: 10, color: _MTI.gray)),
                  Text(
                      '${(progress * 100).toStringAsFixed(0)}% complete',
                      style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _Palette.green)),
                  Text('Week $safeTotal',
                      style: const TextStyle(
                          fontSize: 10, color: _MTI.gray)),
                ]),
            if (_insights!.bestPerformingCourse != null ||
                _insights!.mostAttendedCourse != null) ...[
              const SizedBox(height: 16),
              Divider(
                  height: 1,
                  color: _Palette.green.withOpacity(0.2)),
              const SizedBox(height: 14),
              if (_insights!.bestPerformingCourse != null)
                _buildCountdownStat(
                    '🏆',
                    'Best grade avg',
                    _insights!.bestPerformingCourse!,
                    _Palette.green),
              if (_insights!.mostAttendedCourse != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _buildCountdownStat(
                      '',
                      'Best attendance',
                      _insights!.mostAttendedCourse!,
                      _MTI.blue),
                ),
            ],
          ]),
    );
  }

  Widget _buildCountdownStat(
      String emoji, String label, String value, Color color) {
    return Row(children: [
      Text(emoji, style: const TextStyle(fontSize: 14)),
      const SizedBox(width: 8),
      Text('$label: ',
          style:
          const TextStyle(fontSize: 12, color: _MTI.gray)),
      Expanded(
        child: Text(value,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color),
            overflow: TextOverflow.ellipsis),
      ),
    ]);
  }

  // ── Skeleton ───────────────────────────────────────────────────────────────

  Widget _buildInsightsSkeleton(bool isDark) {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _skCard(isDark,
              child: Row(children: [
                _skBox(isDark, w: 40, h: 40, radius: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _skBox(isDark, h: 14, wFraction: 0.65),
                        const SizedBox(height: 8),
                        _skBox(isDark, h: 11, wFraction: 0.45),
                      ]),
                ),
              ])),
          const SizedBox(height: 12),
          Row(
            children: List.generate(3, (i) {
              final bgColor = [
                (isDark
                    ? _Palette.greenBg.withOpacity(0.06)
                    : _Palette.greenBg.withOpacity(0.5)),
                (isDark
                    ? _Palette.cyanBg.withOpacity(0.06)
                    : _Palette.cyanBg.withOpacity(0.5)),
                (isDark
                    ? _Palette.purpleBg.withOpacity(0.06)
                    : _Palette.purpleBg.withOpacity(0.5)),
              ][i];
              final borderColor = [
                (isDark
                    ? _Palette.green.withOpacity(0.2)
                    : _Palette.greenBg),
                (isDark
                    ? _Palette.cyan.withOpacity(0.2)
                    : _Palette.cyanBg),
                (isDark
                    ? _Palette.purple.withOpacity(0.2)
                    : _Palette.purpleBg),
              ][i];
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(
                      left: i == 0 ? 0 : 5,
                      right: i == 2 ? 0 : 5),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _skBox(isDark, w: 36, h: 36, radius: 18),
                        const SizedBox(height: 10),
                        _skBox(isDark, h: 22, wFraction: 0.55),
                        const SizedBox(height: 6),
                        _skBox(isDark, h: 10, wFraction: 0.8),
                        const SizedBox(height: 4),
                        _skBox(isDark, h: 10, wFraction: 0.6),
                      ]),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),
          Row(children: [
            _skBox(isDark, w: 3, h: 14, radius: 2),
            const SizedBox(width: 8),
            _skBox(isDark, h: 13, w: 140),
          ]),
          const SizedBox(height: 10),
          _skCard(isDark,
              child: Column(children: [
                Row(children: [
                  _skBox(isDark, w: 40, h: 40, radius: 10),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment:
                        CrossAxisAlignment.start,
                        children: [
                          _skBox(isDark, h: 13, wFraction: 0.65),
                          const SizedBox(height: 7),
                          _skBox(isDark, h: 10, wFraction: 0.3),
                        ]),
                  ),
                  const SizedBox(width: 8),
                  _skBox(isDark, w: 44, h: 32, radius: 8),
                ]),
                const SizedBox(height: 14),
                _skBox(isDark, h: 6, radius: 4),
                const SizedBox(height: 6),
                Row(
                    mainAxisAlignment:
                    MainAxisAlignment.spaceBetween,
                    children: [
                      _skBox(isDark, h: 10, w: 80),
                      _skBox(isDark, h: 10, w: 50),
                    ]),
              ])),
          const SizedBox(height: 20),
          Row(children: [
            _skBox(isDark, w: 3, h: 14, radius: 2),
            const SizedBox(width: 8),
            _skBox(isDark, h: 13, w: 120),
          ]),
          const SizedBox(height: 10),
          _skCard(isDark,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _skBox(isDark, h: 10, w: 180),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 80,
                      child: Row(
                        crossAxisAlignment:
                        CrossAxisAlignment.end,
                        children: [
                          0.40,
                          0.65,
                          0.55,
                          0.80,
                          0.70,
                          0.90,
                          0.75
                        ]
                            .map((frac) => Expanded(
                          child: Padding(
                            padding:
                            const EdgeInsets.symmetric(
                                horizontal: 3),
                            child: _skBox(isDark,
                                h: 80 * frac, radius: 4),
                          ),
                        ))
                            .toList(),
                      ),
                    ),
                  ])),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark
                  ? _Palette.greenBg.withOpacity(0.06)
                  : _Palette.greenBg.withOpacity(0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: isDark
                      ? _Palette.green.withOpacity(0.2)
                      : _Palette.greenBg),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    _skBox(isDark, w: 40, h: 40, radius: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            _skBox(isDark,
                                h: 14, wFraction: 0.55),
                            const SizedBox(height: 7),
                            _skBox(isDark,
                                h: 10, wFraction: 0.4),
                          ]),
                    ),
                    _skBox(isDark, w: 80, h: 28, radius: 12),
                  ]),
                  const SizedBox(height: 16),
                  _skBox(isDark, h: 8, radius: 4),
                  const SizedBox(height: 8),
                  Row(
                      mainAxisAlignment:
                      MainAxisAlignment.spaceBetween,
                      children: [
                        _skBox(isDark, h: 10, w: 40),
                        _skBox(isDark, h: 10, w: 70),
                        _skBox(isDark, h: 10, w: 40),
                      ]),
                ]),
          ),
        ]);
  }

  // ── shimmer helpers ────────────────────────────────────────────────────────

  Widget _skBox(bool isDark,
      {double? w,
        double? h,
        double? wFraction,
        double radius = 8}) {
    final color = isDark
        ? Colors.white.withOpacity(0.07)
        : _MTI.grayBorder;
    return LayoutBuilder(builder: (context, constraints) {
      final resolvedW = wFraction != null
          ? constraints.maxWidth * wFraction
          : w;
      return _ShimmerBox(
          width: resolvedW,
          height: h,
          radius: radius,
          color: color);
    });
  }

  Widget _skCard(bool isDark, {required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? _MTI.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color:
            isDark ? _MTI.darkBorder : _MTI.grayBorder),
      ),
      child: child,
    );
  }

  Widget _buildNoInsightsPlaceholder(
      ColorScheme colorScheme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
          color: isDark
              ? _MTI.darkCard
              : _Palette.greenBg.withOpacity(0.4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color:
              isDark ? _MTI.darkBorder : _Palette.greenBg)),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: isDark
                  ? _Palette.cyan.withOpacity(0.12)
                  : _Palette.cyanBg,
              shape: BoxShape.circle),
          child: const Icon(Icons.insights_rounded,
              size: 32, color: _Palette.cyan),
        ),
        const SizedBox(height: 12),
        const Text(
            'Insights will appear here as you hold sessions',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: _MTI.gray)),
      ]),
    );
  }

  // ─────────────────────────────────────────────
  // COURSES CONTENT
  // ─────────────────────────────────────────────

  Widget _buildCoursesContent(ColorScheme colorScheme, bool isDark,
      {int crossAxisCount = 1, bool isTablet = false}) {
    return BlocBuilder<TeacherDashboardCubit,
        TeacherDashboardState>(
      builder: (context, state) {
        if (state is TeacherDashboardLoading &&
            !_usingCachedData) {
          return const SizedBox.shrink();
        }
        if (state is TeacherDashboardLoaded) {
          final filteredCourses =
          _filterCourses(state.courses);
          if (filteredCourses.isEmpty) {
            return _buildEmptyState(colorScheme, isDark);
          }
          if (crossAxisCount > 1) {
            return _buildCoursesGrid(filteredCourses,
                colorScheme, isDark,
                crossAxisCount: crossAxisCount);
          }
          return _buildCoursesList(
              filteredCourses, colorScheme, isDark);
        }
        if (state is TeacherDashboardError &&
            !_usingCachedData) {
          return _buildErrorState(
              state.message, colorScheme, isDark);
        }
        if (_usingCachedData) {
          return _buildCachedDataPlaceholder(
              colorScheme, isDark);
        }
        return const SizedBox();
      },
    );
  }

  Widget _buildCachedDataPlaceholder(
      ColorScheme colorScheme, bool isDark) {
    return FutureBuilder<List<Map<String, dynamic>>?>(
      future:
      _cacheService.getCachedCourses(widget.facultyId),
      builder: (context, snapshot) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return Center(
              child: CircularProgressIndicator(
                  color: _MTI.blue));
        }
        if (snapshot.hasData &&
            snapshot.data != null &&
            snapshot.data!.isNotEmpty) {
          final cachedCourses = snapshot.data!
              .map((map) => CachedCourse.fromMap(map))
              .toList();
          final filteredCourses = _filterCourses(cachedCourses);
          if (filteredCourses.isEmpty) {
            return _buildEmptyState(colorScheme, isDark);
          }
          return Column(
            children: filteredCourses
                .asMap()
                .entries
                .map((entry) {
              final index  = entry.key;
              final course = entry.value;
              return KeyedSubtree(
                  key: ValueKey(course.offeringId),
                  child: _buildCourseCardNew(
                      offeringId: course.offeringId,
                      courseTitle: course.courseTitle,
                      courseCode: course.courseCode,
                      schedule: course.schedule,
                      index: index,
                      colorScheme: colorScheme,
                      isDark: isDark));
            }).toList(),
          );
        }
        return _buildEmptyState(colorScheme, isDark);
      },
    );
  }

  List<dynamic> _filterCourses(List<dynamic> courses) {
    final filtered = courses.where((course) {
      if (_searchQuery.isEmpty) return true;
      final query = _searchQuery.toLowerCase();
      return course.courseTitle
          .toLowerCase()
          .contains(query) ||
          course.courseCode.toLowerCase().contains(query);
    }).toList();

    filtered.sort((a, b) {
      final aExpired = _isScheduleExpired(a.schedule);
      final bExpired = _isScheduleExpired(b.schedule);
      if (aExpired != bExpired) {
        return aExpired ? 1 : -1;
      }
      final aStart = _extractStartMinuteOfDay(a.schedule);
      final bStart = _extractStartMinuteOfDay(b.schedule);
      return aStart.compareTo(bStart);
    });
    return filtered;
  }

  int _extractStartMinuteOfDay(String schedule) {
    final parts = schedule.split('|');
    final timePart = parts.length > 1 ? parts[1] : schedule;
    final rangeParts = timePart.split('-');
    if (rangeParts.isEmpty) return 0;
    final start = _parseHourMinute(rangeParts.first);
    if (start == null) return 0;
    return (start.$1 * 60) + start.$2;
  }

  (int, int)? _parseHourMinute(String raw) {
    final match = RegExp(r'(\d{1,2}):(\d{2})(?::\d{2})?').firstMatch(raw);
    if (match == null) return null;
    final h = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return (h, m);
  }

  bool _isScheduleExpired(String schedule) {
    final parts = schedule.split('|');
    final timePart = parts.length > 1 ? parts[1] : schedule;
    final rangeParts = timePart.split('-');
    if (rangeParts.length < 2) return false;
    final endHm = _parseHourMinute(rangeParts[1]);
    if (endHm == null) return false;
    final now = DateTime.now();
    final endToday = DateTime(now.year, now.month, now.day, endHm.$1, endHm.$2);
    return now.isAfter(endToday.add(const Duration(minutes: 10)));
  }

  Widget _buildCoursesList(List<dynamic> courses,
      ColorScheme colorScheme, bool isDark) {
    return Column(
      children: courses.asMap().entries.map((entry) {
        final index  = entry.key;
        final course = entry.value;
        final courseKey = course is CachedCourse
            ? course.offeringId
            : (course is Map
            ? course['offeringId']?.toString()
            : null) ??
            'course_$index';
        return KeyedSubtree(
          key: ValueKey(courseKey),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(
                milliseconds: 300 + (index * 80)),
            builder: (context, value, child) =>
                Transform.translate(
                    offset: Offset(0, 16 * (1 - value)),
                    child: Opacity(
                        opacity: value, child: child)),
            child: _buildCourseCardNew(
                offeringId: course.offeringId,
                courseTitle: course.courseTitle,
                courseCode: course.courseCode,
                schedule: course.schedule,
                index: index,
                colorScheme: colorScheme,
                isDark: isDark),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCoursesGrid(List<dynamic> courses,
      ColorScheme colorScheme, bool isDark,
      {required int crossAxisCount}) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 1.5,
      ),
      itemCount: courses.length,
      itemBuilder: (context, index) {
        final course = courses[index];
        final courseKey = course is CachedCourse
            ? course.offeringId
            : (course is Map
            ? course['offeringId']?.toString()
            : null) ??
            'grid_$index';
        return KeyedSubtree(
          key: ValueKey(courseKey),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(
                milliseconds: 300 + (index * 80)),
            builder: (context, value, child) =>
                Transform.translate(
                    offset: Offset(0, 16 * (1 - value)),
                    child: Opacity(
                        opacity: value, child: child)),
            child: _buildCourseCardNew(
                offeringId: course.offeringId,
                courseTitle: course.courseTitle,
                courseCode: course.courseCode,
                schedule: course.schedule,
                index: index,
                colorScheme: colorScheme,
                isDark: isDark,
                isGrid: true),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(
      ColorScheme colorScheme, bool isDark) {
    final isTA = widget.role == 'teacher_assistant';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48.0),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
                color: isDark
                    ? _MTI.darkCard
                    : _MTI.grayLight,
                shape: BoxShape.circle),
            child: Icon(
                _searchQuery.isEmpty
                    ? Icons.event_busy_rounded
                    : Icons.search_off_rounded,
                size: 48,
                color: _MTI.gray),
          ),
          const SizedBox(height: 20),
          Text(
              _searchQuery.isEmpty
                  ? (isTA
                  ? 'No sections scheduled for today'
                  : 'No lectures scheduled for today')
                  : 'No items found',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color:
                  isDark ? Colors.white : _MTI.grayDark)),
          const SizedBox(height: 6),
          Text(
              _searchQuery.isEmpty
                  ? 'Enjoy your day off! 🎉'
                  : 'Try different search terms',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: _MTI.gray, fontSize: 13)),
        ]),
      ),
    );
  }

  Widget _buildErrorState(String message,
      ColorScheme colorScheme, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48.0),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
                color: _MTI.dangerBg,
                shape: BoxShape.circle),
            child: const Icon(Icons.error_outline_rounded,
                size: 44, color: _MTI.danger),
          ),
          const SizedBox(height: 20),
          Text('Something went wrong',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? Colors.white
                      : _MTI.grayDark)),
          const SizedBox(height: 6),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: _MTI.gray, fontSize: 13)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _loadDashboardData,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try Again'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _MTI.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                  horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
          ),
        ]),
      ),
    );
  }

  // ─────────────────────────────────────────────
  // SESSION DIALOG
  // ─────────────────────────────────────────────

  void _showSessionConfigDialog(BuildContext context,
      String instanceId, String courseTitle, String courseCode) {
    final theme       = Theme.of(context);
    final isDark      = theme.brightness == Brightness.dark;
    final durationController =
    TextEditingController(text: '10');
    final isSmallScreen =
        MediaQuery.of(context).size.width <
            ResponsiveBreakpoints.tablet;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        backgroundColor:
        isDark ? _MTI.darkCard : Colors.white,
        insetPadding: EdgeInsets.symmetric(
            horizontal: isSmallScreen ? 16 : 40,
            vertical: 24),
        title:
        Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                  height: 3,
                  decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [_MTI.blue, _MTI.orange]),
                      borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 14),
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: _MTI.blueLight,
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: _MTI.blue,
                      size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Text('Start Session',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white
                                    : _MTI.grayDark,
                                fontSize:
                                isSmallScreen ? 17 : 19)),
                        if (_isOffline)
                          const Text('Offline mode',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: _MTI.orange,
                                  fontWeight:
                                  FontWeight.w600)),
                      ]),
                ),
              ]),
            ]),
        content: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth:
              isSmallScreen ? double.infinity : 400),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment:
              CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: isDark
                          ? _MTI.darkSurface
                          : _MTI.grayLight,
                      borderRadius:
                      BorderRadius.circular(12),
                      border: Border.all(
                          color: isDark
                              ? _MTI.darkBorder
                              : _MTI.grayBorder)),
                  child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Text(courseTitle,
                            style: TextStyle(
                                fontWeight:
                                FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : _MTI.grayDark,
                                fontSize: isSmallScreen
                                    ? 14
                                    : 15)),
                        const SizedBox(height: 6),
                        Container(
                          padding:
                          const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3),
                          decoration: BoxDecoration(
                              color: _MTI.blueLight,
                              borderRadius:
                              BorderRadius.circular(5)),
                          child: Text(courseCode,
                              style: const TextStyle(
                                  color: _MTI.blue,
                                  fontSize: 12,
                                  fontWeight:
                                  FontWeight.w700)),
                        ),
                      ]),
                ),
                if (_isOffline) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                        color: _MTI.warningBg,
                        borderRadius:
                        BorderRadius.circular(12),
                        border: Border.all(
                            color: _MTI.orangeMid)),
                    child: Row(children: [
                      const Icon(
                          Icons.info_outline_rounded,
                          color: _MTI.orange,
                          size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(
                              ErrorMessages
                                  .offlineSessionSyncNote,
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: _MTI.warning))),
                    ]),
                  ),
                ],
                const SizedBox(height: 20),
                Text('QR Code Validity (Minutes)',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Colors.white
                            : _MTI.grayDark,
                        fontSize: 13)),
                const SizedBox(height: 8),
                TextField(
                  controller: durationController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: 'e.g., 10',
                    prefixIcon: const Icon(
                        Icons.timer_outlined,
                        color: _MTI.blue,
                        size: 20),
                    border: OutlineInputBorder(
                        borderRadius:
                        BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: isDark
                                ? _MTI.darkBorder
                                : _MTI.grayBorder)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius:
                        BorderRadius.circular(12),
                        borderSide: BorderSide(
                            color: isDark
                                ? _MTI.darkBorder
                                : _MTI.grayBorder)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius:
                        BorderRadius.circular(12),
                        borderSide: const BorderSide(
                            color: _MTI.blue, width: 1.5)),
                    filled: true,
                    fillColor: isDark
                        ? _MTI.darkSurface
                        : _MTI.grayLight,
                  ),
                ),
              ]),
        ),
        actionsPadding:
        const EdgeInsets.fromLTRB(20, 0, 20, 18),
        actions: [
          if (isSmallScreen)
            Column(
                crossAxisAlignment:
                CrossAxisAlignment.stretch,
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      final duration = int.tryParse(
                          durationController.text) ??
                          10;
                      Navigator.pop(ctx);
                      _startSession(context, instanceId,
                          courseTitle, courseCode, duration);
                    },
                    icon: const Icon(
                        Icons.qr_code_2_rounded,
                        size: 18),
                    label: const Text('Generate QR'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _MTI.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                          BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel',
                        style: TextStyle(
                            color: _MTI.gray,
                            fontWeight: FontWeight.w500)),
                  ),
                ])
          else ...[
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel',
                  style: TextStyle(
                      color: _MTI.gray,
                      fontWeight: FontWeight.w500)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                final duration =
                    int.tryParse(durationController.text) ??
                        10;
                Navigator.pop(ctx);
                _startSession(context, instanceId,
                    courseTitle, courseCode, duration);
              },
              icon: const Icon(Icons.qr_code_2_rounded,
                  size: 18),
              label: const Text('Generate QR'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _MTI.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 11),
                shape: RoundedRectangleBorder(
                    borderRadius:
                    BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // START SESSION
  // ─────────────────────────────────────────────

  Future<void> _startSession(
      BuildContext context,
      String instanceId,
      String courseTitle,
      String courseCode,
      int durationMinutes) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(
            child: CircularProgressIndicator(
                color: _MTI.blue)),
      );

      if (_isOffline) {
        final offlineService = OfflineSessionService();
        await offlineService.createOfflineSession(
          offeringId: instanceId,
          courseTitle: courseTitle,
          courseCode: courseCode,
          durationMinutes: durationMinutes,
        );
      }

      if (!context.mounted) return;
      Navigator.pop(context);

      Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MultiBlocProvider(
              providers: [
                BlocProvider.value(
                    value:
                    context.read<LiveAttendanceCubit>()),
                BlocProvider(
                    create: (_) =>
                        OfflineLiveAttendanceCubit()),
              ],
              child: LiveAttendanceScreen(
                sessionId: instanceId,
                courseTitle: courseTitle,
                durationMinutes: durationMinutes,
                instructorName: widget.facultyName,
                role: widget.role,
                isOffline: _isOffline,
              ),
            ),
          ));
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('❌ Error starting session: $e');
        debugPrint('📍 Stack trace: $stackTrace');
      }
      if (context.mounted) {
        Navigator.pop(context);
        showTeacherStyleSnackBar(
            context,
            ErrorMessages.toUserMessage(e.toString()),
            isError: true,
            duration: const Duration(seconds: 5));
      }
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OFFLINE CACHE SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class OfflineCacheService {
  Future<void> cacheTodayCourses(
      String facultyId, List<dynamic> courses) async {
    try {
      final coursesJson = courses.map((course) => {
        'offeringId': course.offeringId ?? '',
        'courseTitle': course.courseTitle ?? '',
        'courseCode': course.courseCode ?? '',
        'schedule': course.schedule ?? '',
      }).toList();
      await AppStorageService.setString(
          StorageKeys.cachedTodayCoursesForUser(facultyId),
          jsonEncode(coursesJson));
      await AppStorageService.setString(
          StorageKeys.cacheLastUpdateForUser(facultyId),
          DateTime.now().toIso8601String());
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Error caching courses: $e');
    }
  }

  Future<List<Map<String, dynamic>>?> getCachedCourses(
      String facultyId) async {
    try {
      final coursesString = await AppStorageService.getString(
          StorageKeys.cachedTodayCoursesForUser(facultyId));
      if (coursesString == null) return null;
      final List<dynamic> coursesList =
      jsonDecode(coursesString);
      return coursesList.cast<Map<String, dynamic>>();
    } catch (e) {
      return null;
    }
  }

  Future<void> cacheStatistics(String facultyId,
      {required int activeSessions,
        required int totalStudents}) async {
    try {
      await AppStorageService.setString(
          StorageKeys.cachedActiveSessionsForUser(facultyId),
          activeSessions.toString());
      await AppStorageService.setString(
          StorageKeys.cachedTotalStudentsForUser(facultyId),
          totalStudents.toString());
    } catch (_) {}
  }

  Future<Map<String, int>?> getCachedStatistics(
      String facultyId) async {
    try {
      final a = await AppStorageService.getString(
          StorageKeys.cachedActiveSessionsForUser(facultyId));
      final b = await AppStorageService.getString(
          StorageKeys.cachedTotalStudentsForUser(facultyId));
      if (a == null || b == null) return null;
      final as_ = int.tryParse(a);
      final bs  = int.tryParse(b);
      if (as_ == null || bs == null) return null;
      return {'activeSessions': as_, 'totalStudents': bs};
    } catch (_) {
      return null;
    }
  }

  Future<void> cacheProfileImage(
      String facultyId, String? imageUrl) async {
    try {
      if (imageUrl == null || imageUrl.isEmpty) return;
      await AppStorageService.setString(
          StorageKeys.cachedProfileImageForUser(facultyId),
          imageUrl);
    } catch (_) {}
  }

  Future<String?> getCachedProfileImage(
      String facultyId) async {
    try {
      return await AppStorageService.getString(
          StorageKeys.cachedProfileImageForUser(facultyId));
    } catch (_) {
      return null;
    }
  }

  Future<DateTime?> getLastUpdateTime(
      String facultyId) async {
    try {
      final d = await AppStorageService.getString(
          StorageKeys.cacheLastUpdateForUser(facultyId));
      if (d == null) return null;
      return DateTime.parse(d);
    } catch (_) {
      return null;
    }
  }

  Future<bool> isCacheStale(String facultyId) async {
    final lastUpdate = await getLastUpdateTime(facultyId);
    if (lastUpdate == null) return true;
    return DateTime.now().difference(lastUpdate).inHours >= 24;
  }

  Future<void> clearCache(String facultyId) async {
    try {
      await AppStorageService.remove(
          StorageKeys.cachedTodayCoursesForUser(facultyId));
      await AppStorageService.remove(
          StorageKeys.cachedActiveSessionsForUser(facultyId));
      await AppStorageService.remove(
          StorageKeys.cachedTotalStudentsForUser(facultyId));
      await AppStorageService.remove(
          StorageKeys.cachedProfileImageForUser(facultyId));
      await AppStorageService.remove(
          StorageKeys.cacheLastUpdateForUser(facultyId));
    } catch (_) {}
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER BOX
// ─────────────────────────────────────────────────────────────────────────────

class _ShimmerBox extends StatefulWidget {
  final double? width;
  final double? height;
  final double  radius;
  final Color   color;

  const _ShimmerBox(
      {this.width, this.height, this.radius = 8, required this.color});

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double>   _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600))
      ..repeat();
    _anim =
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: const Alignment(-1.5, 0),
            end: const Alignment(1.5, 0),
            stops: [
              (_anim.value - 0.3).clamp(0.0, 1.0),
              _anim.value.clamp(0.0, 1.0),
              (_anim.value + 0.3).clamp(0.0, 1.0),
            ],
            colors: [
              widget.color,
              widget.color.withOpacity(0.4),
              widget.color,
            ],
          ),
        ),
      ),
    );
  }
}