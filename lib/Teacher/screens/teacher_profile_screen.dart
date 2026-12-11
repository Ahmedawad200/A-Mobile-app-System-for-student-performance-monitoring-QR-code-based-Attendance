import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';
import 'package:qra/Teacher/screens/statistics%20screen/StatisticsCubit.dart';
import 'package:qra/Teacher/screens/statistics%20screen/statistics%20page.dart';

import '../../face recognition_  my version/Faculty_add_face_screen.dart';
import '../../offlline scan QR/ConnectivityService.dart';
import '../../shared/utils/app_colors.dart';
import '../../shared/widgets/animated_gradient_background.dart';
import '../../shared/widgets/theme_toggle_button.dart';
import '../../shared/widgets/logout_button.dart';
import '../viewmodels/teacher_assistant/teacher_assistant_cubit.dart';
import '../views/manual_attendance/manual_attendance_screen.dart';
import '../views/manual_grades/manual_grade_entry_screen.dart';
import '../views/teacher_assistants/teacher_assistant_list_screen.dart';
import '../widgets/profile_header_widget.dart';
import 'Help support screen.dart';
import 'Privacy security.dart';
import 'notification.dart';
import 'prediction_settings_screen.dart';
import '../../face recognition_  my version/FaceEmbeddingService.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PROFILE INSIGHTS DATA MODEL
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileInsights {
  final int totalCoursesEverTaught;
  final int totalStudentsEverTaught;
  final int totalSessionsEverHeld;
  final int semesterStudents;
  final int semesterCourses;
  final double semesterAvgAttendance;
  final double semesterAvgGrade;
  final String? topCourseByAttendance;
  final double topCourseAttendanceRate;
  final String? topStudentName;
  final int studentsPassedTotal;
  final int deptFacultyCount;
  final int scannedSessionsCount;
  final int totalSessionsCount;
  final DateTime? cachedAt;
  final bool isFromCache;

  _ProfileInsights({
    required this.totalCoursesEverTaught,
    required this.totalStudentsEverTaught,
    required this.totalSessionsEverHeld,
    required this.semesterStudents,
    required this.semesterCourses,
    required this.semesterAvgAttendance,
    required this.semesterAvgGrade,
    this.topCourseByAttendance,
    required this.topCourseAttendanceRate,
    this.topStudentName,
    required this.studentsPassedTotal,
    required this.deptFacultyCount,
    required this.scannedSessionsCount,
    required this.totalSessionsCount,
    this.cachedAt,
    this.isFromCache = false,
  });

  // Convert to JSON for caching
  Map<String, dynamic> toJson() {
    return {
      'totalCoursesEverTaught': totalCoursesEverTaught,
      'totalStudentsEverTaught': totalStudentsEverTaught,
      'totalSessionsEverHeld': totalSessionsEverHeld,
      'semesterStudents': semesterStudents,
      'semesterCourses': semesterCourses,
      'semesterAvgAttendance': semesterAvgAttendance,
      'semesterAvgGrade': semesterAvgGrade,
      'topCourseByAttendance': topCourseByAttendance,
      'topCourseAttendanceRate': topCourseAttendanceRate,
      'topStudentName': topStudentName,
      'studentsPassedTotal': studentsPassedTotal,
      'deptFacultyCount': deptFacultyCount,
      'scannedSessionsCount': scannedSessionsCount,
      'totalSessionsCount': totalSessionsCount,
      'cachedAt': DateTime.now().toIso8601String(),
    };
  }

  // Create from JSON (cached data)
  factory _ProfileInsights.fromJson(Map<String, dynamic> json) {
    return _ProfileInsights(
      totalCoursesEverTaught: json['totalCoursesEverTaught'] ?? 0,
      totalStudentsEverTaught: json['totalStudentsEverTaught'] ?? 0,
      totalSessionsEverHeld: json['totalSessionsEverHeld'] ?? 0,
      semesterStudents: json['semesterStudents'] ?? 0,
      semesterCourses: json['semesterCourses'] ?? 0,
      semesterAvgAttendance: (json['semesterAvgAttendance'] ?? 0).toDouble(),
      semesterAvgGrade: (json['semesterAvgGrade'] ?? 0).toDouble(),
      topCourseByAttendance: json['topCourseByAttendance'],
      topCourseAttendanceRate:
      (json['topCourseAttendanceRate'] ?? 0).toDouble(),
      topStudentName: json['topStudentName'],
      studentsPassedTotal: json['studentsPassedTotal'] ?? 0,
      deptFacultyCount: json['deptFacultyCount'] ?? 1,
      scannedSessionsCount: json['scannedSessionsCount'] ?? 0,
      totalSessionsCount: json['totalSessionsCount'] ?? 0,
      cachedAt: json['cachedAt'] != null
          ? DateTime.tryParse(json['cachedAt'])
          : null,
      isFromCache: true,
    );
  }

  // Create a copy with isFromCache flag
  _ProfileInsights copyWith({bool? isFromCache, DateTime? cachedAt}) {
    return _ProfileInsights(
      totalCoursesEverTaught: totalCoursesEverTaught,
      totalStudentsEverTaught: totalStudentsEverTaught,
      totalSessionsEverHeld: totalSessionsEverHeld,
      semesterStudents: semesterStudents,
      semesterCourses: semesterCourses,
      semesterAvgAttendance: semesterAvgAttendance,
      semesterAvgGrade: semesterAvgGrade,
      topCourseByAttendance: topCourseByAttendance,
      topCourseAttendanceRate: topCourseAttendanceRate,
      topStudentName: topStudentName,
      studentsPassedTotal: studentsPassedTotal,
      deptFacultyCount: deptFacultyCount,
      scannedSessionsCount: scannedSessionsCount,
      totalSessionsCount: totalSessionsCount,
      cachedAt: cachedAt ?? this.cachedAt,
      isFromCache: isFromCache ?? this.isFromCache,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROFILE INSIGHTS CACHE SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileInsightsCacheService {
  static const String _cacheKeyPrefix = 'profile_insights_';
  static const Duration _cacheExpiry = Duration(hours: 24);

  Future<void> cacheInsights(
      String facultyId, String role, _ProfileInsights insights) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getCacheKey(facultyId, role);
      final jsonString = jsonEncode(insights.toJson());
      await prefs.setString(key, jsonString);
      debugPrint('[InsightsCache] Cached insights for $facultyId');
    } catch (e) {
      debugPrint('[InsightsCache] Error caching: $e');
    }
  }

  Future<_ProfileInsights?> getCachedInsights(
      String facultyId, String role) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getCacheKey(facultyId, role);
      final jsonString = prefs.getString(key);

      if (jsonString == null) {
        debugPrint('[InsightsCache] No cache found for $facultyId');
        return null;
      }

      final json = jsonDecode(jsonString) as Map<String, dynamic>;
      final insights = _ProfileInsights.fromJson(json);

      // Check if cache is expired
      if (insights.cachedAt != null) {
        final age = DateTime.now().difference(insights.cachedAt!);
        if (age > _cacheExpiry) {
          debugPrint('[InsightsCache] Cache expired for $facultyId');
          // Don't return null - still return stale data for offline use
          // but mark it as potentially stale
        }
      }

      debugPrint('[InsightsCache] Loaded cached insights for $facultyId');
      return insights;
    } catch (e) {
      debugPrint('[InsightsCache] Error loading cache: $e');
      return null;
    }
  }

  Future<void> clearCache(String facultyId, String role) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getCacheKey(facultyId, role);
      await prefs.remove(key);
      debugPrint('[InsightsCache] Cleared cache for $facultyId');
    } catch (e) {
      debugPrint('[InsightsCache] Error clearing cache: $e');
    }
  }

  String _getCacheKey(String facultyId, String role) {
    return '$_cacheKeyPrefix${role}_$facultyId';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROFILE INSIGHTS SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileInsightsService {
  final _db = Supabase.instance.client;
  final _cacheService = _ProfileInsightsCacheService();
  final ConnectivityService_ _connectivityService;

  _ProfileInsightsService(this._connectivityService);

  Future<_ProfileInsights> fetch(String facultyId, String role) async {
    final isOnline = _connectivityService.isOnline;

    debugPrint(
        '[ProfileInsights] Fetching for $facultyId, online: $isOnline');

    if (!isOnline) {
      // Offline - try to load from cache
      debugPrint('[ProfileInsights] Offline mode - loading from cache');
      final cached = await _cacheService.getCachedInsights(facultyId, role);
      if (cached != null) {
        debugPrint('[ProfileInsights] Returning cached data');
        return cached;
      }
      debugPrint('[ProfileInsights] No cache available');
      return _empty(isFromCache: false);
    }

    // Online - try to fetch from server
    try {
      _ProfileInsights insights;
      if (role == 'teacher_assistant') {
        insights = await _fetchForTA(facultyId);
      } else {
        insights = await _fetchForFaculty(facultyId);
      }

      // Cache the fresh data
      await _cacheService.cacheInsights(facultyId, role, insights);
      debugPrint('[ProfileInsights] Fetched and cached fresh data');

      return insights;
    } catch (e) {
      debugPrint('[ProfileInsights] Online fetch error: $e');

      // Try to return cached data as fallback
      final cached = await _cacheService.getCachedInsights(facultyId, role);
      if (cached != null) {
        debugPrint('[ProfileInsights] Returning cached data as fallback');
        return cached;
      }

      return _empty(isFromCache: false);
    }
  }

  Future<_ProfileInsights> _fetchForFaculty(String facultyId) async {
    try {
      final now = DateTime.now();
      final semester = now.month >= 8 ? 'FALL' : 'SPRING';
      final academicYear = now.month >= 8
          ? '${now.year}/${now.year + 1}'
          : '${now.year - 1}/${now.year}';

      debugPrint('════════════════════════════════════════════════════');
      debugPrint(
          '📊 [ProfileInsights] faculty=$facultyId | $semester $academicYear');
      debugPrint('════════════════════════════════════════════════════');

      final allOfferings = (await _db
          .from('lecturecourseoffering')
          .select('lectureofferingid, coursecode')
          .eq('facultysnn', facultyId))
      as List<dynamic>;

      final allOfferingIds =
      allOfferings.map((o) => o['lectureofferingid'] as String).toList();

      final semOfferings = allOfferingIds.isEmpty
          ? <dynamic>[]
          : (await _db
          .from('lecturecourseoffering')
          .select('lectureofferingid, coursecode')
          .eq('facultysnn', facultyId)
          .eq('semester', semester)
          .eq('academicyear', academicYear)) as List<dynamic>;

      final semOfferingIds =
      semOfferings.map((o) => o['lectureofferingid'] as String).toList();

      final uniqueSemCourseCodes =
      semOfferings.map((o) => o['coursecode'] as String).toSet();
      final semesterCourseCount = uniqueSemCourseCodes.length;

      debugPrint(
          '📚 Offerings: ${allOfferings.length} ever | ${semOfferings.length} this sem');
      debugPrint(
          '📖 Unique courses this semester: $uniqueSemCourseCodes → count=$semesterCourseCount');

      int totalStudents = 0;
      if (allOfferingIds.isNotEmpty) {
        final enrolled = (await _db
            .from('lectureenrollment')
            .select('studentid')
            .inFilter('lectureofferingid', allOfferingIds)) as List<dynamic>;
        totalStudents = enrolled.map((e) => e['studentid']).toSet().length;
      }

      int semStudents = 0;
      if (semOfferingIds.isNotEmpty) {
        final enrolled = (await _db
            .from('lectureenrollment')
            .select('studentid')
            .inFilter('lectureofferingid', semOfferingIds)) as List<dynamic>;
        semStudents = enrolled.map((e) => e['studentid']).toSet().length;
      }

      debugPrint('👥 Students: $totalStudents ever | $semStudents this sem');

      int totalSessions = 0;
      if (allOfferingIds.isNotEmpty) {
        final instances = (await _db
            .from('lectureinstance')
            .select('linstanceid')
            .inFilter('lectureofferingid', allOfferingIds)) as List<dynamic>;
        totalSessions = instances.length;
      }

      debugPrint('🕐 Total sessions ever: $totalSessions');

      double semAttendanceAvg = 0;
      String? topCourseName;
      double topCourseRate = 0;
      int scannedSessions = 0;
      int totalSemSessions = 0;

      if (semOfferingIds.isNotEmpty) {
        final allSemInstances = (await _db
            .from('lectureinstance')
            .select('linstanceid, lectureofferingid')
            .inFilter('lectureofferingid', semOfferingIds)) as List<dynamic>;

        totalSemSessions = allSemInstances.length;

        final allSemIids =
        allSemInstances.map((i) => i['linstanceid'] as String).toList();

        List<dynamic> allSemAttendance = [];
        if (allSemIids.isNotEmpty) {
          allSemAttendance = (await _db
              .from('lectureattendance')
              .select('studentid, linstanceid')
              .inFilter('linstanceid', allSemIids)
              .eq('ispresent', true)) as List<dynamic>;
        }

        final allSemEnrolled = (await _db
            .from('lectureenrollment')
            .select('studentid, lectureofferingid')
            .inFilter('lectureofferingid', semOfferingIds)) as List<dynamic>;

        final instancesByOffering = <String, List<String>>{};
        for (final i in allSemInstances) {
          final oid = i['lectureofferingid'] as String;
          final iid = i['linstanceid'] as String;
          instancesByOffering.putIfAbsent(oid, () => []).add(iid);
        }

        final enrolledByOffering = <String, int>{};
        for (final e in allSemEnrolled) {
          final oid = e['lectureofferingid'] as String;
          enrolledByOffering[oid] = (enrolledByOffering[oid] ?? 0) + 1;
        }

        final presentByInstance = <String, int>{};
        for (final a in allSemAttendance) {
          final iid = a['linstanceid'] as String;
          presentByInstance[iid] = (presentByInstance[iid] ?? 0) + 1;
        }

        final instancesWithScans = presentByInstance.keys.toSet();
        scannedSessions = instancesWithScans.length;

        debugPrint(
            '📋 Instances with actual scans: $scannedSessions / $totalSemSessions');

        final ratesByCourseCode = <String, List<double>>{};
        double sumRates = 0;
        int validOfferingCount = 0;

        for (final oid in semOfferingIds) {
          final allIids = instancesByOffering[oid] ?? [];
          final scannedIids =
          allIids.where((iid) => instancesWithScans.contains(iid)).toList();
          final enrolledCount = enrolledByOffering[oid] ?? 0;

          if (scannedIids.isEmpty || enrolledCount == 0) continue;

          int presentTotal = 0;
          for (final iid in scannedIids) {
            presentTotal += presentByInstance[iid] ?? 0;
          }

          final rate =
              (presentTotal / (scannedIids.length * enrolledCount)) * 100;
          sumRates += rate;
          validOfferingCount++;

          final courseCode = semOfferings.firstWhere(
                (o) => o['lectureofferingid'] == oid,
            orElse: () => <String, dynamic>{},
          )['coursecode'] as String? ??
              oid;

          ratesByCourseCode.putIfAbsent(courseCode, () => []).add(rate);
        }

        semAttendanceAvg =
        validOfferingCount > 0 ? sumRates / validOfferingCount : 0;

        for (final entry in ratesByCourseCode.entries) {
          final avgRate =
              entry.value.reduce((a, b) => a + b) / entry.value.length;
          if (avgRate > topCourseRate) {
            topCourseRate = avgRate;
            topCourseName = entry.key;
          }
        }
      }

      double semGradeAvg = 0;
      int passedCount = 0;
      if (semOfferingIds.isNotEmpty) {
        final grades = (await _db
            .from('evaluationsheet')
            .select('totalgrade')
            .inFilter('lectureofferingid', semOfferingIds)
            .not('totalgrade', 'is', null)) as List<dynamic>;

        if (grades.isNotEmpty) {
          double sum = 0;
          for (final g in grades) {
            final v = (g['totalgrade'] as num).toDouble();
            sum += v;
            if (v >= 60) passedCount++;
          }
          semGradeAvg = sum / grades.length;
        }
      }

      int deptCount = 1;
      try {
        final facultyRow = await _db
            .from('faculty')
            .select('depcode')
            .eq('facultysnn', facultyId)
            .maybeSingle();

        final depcode = facultyRow?['depcode'] as String?;
        if (depcode != null) {
          final deptFaculty = (await _db
              .from('faculty')
              .select('facultysnn')
              .eq('depcode', depcode)) as List<dynamic>;
          deptCount = deptFaculty.length;
        }
      } catch (e) {
        debugPrint('⚠️  dept lookup error: $e');
      }

      String? topStudent;
      if (semOfferingIds.isNotEmpty) {
        try {
          final instances = (await _db
              .from('lectureinstance')
              .select('linstanceid')
              .inFilter('lectureofferingid', semOfferingIds)) as List<dynamic>;

          final iids =
          instances.map((i) => i['linstanceid'] as String).toList();

          if (iids.isNotEmpty) {
            final attendance = (await _db
                .from('lectureattendance')
                .select('studentid')
                .inFilter('linstanceid', iids)
                .eq('ispresent', true)) as List<dynamic>;

            final Map<String, int> counts = {};
            for (final a in attendance) {
              final sid = a['studentid'] as String;
              counts[sid] = (counts[sid] ?? 0) + 1;
            }

            if (counts.isNotEmpty) {
              final enrolledThisSem = (await _db
                  .from('lectureenrollment')
                  .select('studentid')
                  .inFilter('lectureofferingid', semOfferingIds))
              as List<dynamic>;

              final enrolledIds =
              enrolledThisSem.map((e) => e['studentid'] as String).toSet();

              final enrolledCounts = Map.fromEntries(
                counts.entries.where((e) => enrolledIds.contains(e.key)),
              );

              if (enrolledCounts.isNotEmpty) {
                final topSid = enrolledCounts.entries
                    .reduce((a, b) => a.value > b.value ? a : b)
                    .key;

                final studentRow = await _db
                    .from('student')
                    .select('fullname')
                    .eq('studentid', topSid)
                    .maybeSingle();
                topStudent = studentRow?['fullname'] as String?;
              }
            }
          }
        } catch (e) {
          debugPrint('⚠️  top student error: $e');
        }
      }

      return _ProfileInsights(
        totalCoursesEverTaught: allOfferings.length,
        totalStudentsEverTaught: totalStudents,
        totalSessionsEverHeld: totalSessions,
        semesterStudents: semStudents,
        semesterCourses: semesterCourseCount,
        semesterAvgAttendance: semAttendanceAvg,
        semesterAvgGrade: semGradeAvg,
        topCourseByAttendance: topCourseName,
        topCourseAttendanceRate: topCourseRate,
        topStudentName: topStudent,
        studentsPassedTotal: passedCount,
        deptFacultyCount: deptCount,
        scannedSessionsCount: scannedSessions,
        totalSessionsCount: totalSemSessions,
        isFromCache: false,
      );
    } catch (e) {
      debugPrint('💥 [ProfileInsights] FATAL ERROR: $e');
      rethrow;
    }
  }

  Future<_ProfileInsights> _fetchForTA(String taId) async {
    debugPrint('════════════════════════════════════════════════════');
    debugPrint('📊 [ProfileInsights-TA] Starting fetch for TA: $taId');
    debugPrint('════════════════════════════════════════════════════');

    final now = DateTime.now();
    final semester = now.month >= 8 ? 'FALL' : 'SPRING';
    final academicYear = now.month >= 8
        ? '${now.year}/${now.year + 1}'
        : '${now.year - 1}/${now.year}';

    final allSections = (await _db.from('sectionta').select(
        'sectionofferingid, sectioncourseoffering(coursecode, course(coursename), semester, academicyear)')
        .eq('tasnn', taId)) as List<dynamic>;

    final allSectionIds =
    allSections.map((s) => s['sectionofferingid'] as String).toList();

    final allUniqueCourses = allSections
        .map((s) => s['sectioncourseoffering']?['coursecode'] as String?)
        .whereType<String>()
        .toSet();

    final semSections = allSections.where((s) {
      final offering = s['sectioncourseoffering'];
      final offeringSemester = offering?['semester'] as String?;
      final offeringYear = offering?['academicyear'] as String?;
      return offeringSemester == semester ||
          (offeringSemester == 'BOTH' && offeringYear == academicYear);
    }).toList();

    final semSectionIds =
    semSections.map((s) => s['sectionofferingid'] as String).toList();

    final semUniqueCourses = semSections
        .map((s) => s['sectioncourseoffering']?['coursecode'] as String?)
        .whereType<String>()
        .toSet();

    if (semSectionIds.isEmpty) {
      return _empty(isFromCache: false);
    }

    int totalStudentsEver = 0;
    if (allSectionIds.isNotEmpty) {
      final allEnrolled = (await _db
          .from('sectionenrollment')
          .select('studentid')
          .inFilter('sectionofferingid', allSectionIds)) as List<dynamic>;
      totalStudentsEver =
          allEnrolled.map((e) => e['studentid']).toSet().length;
    }

    int totalSessionsEver = 0;
    if (allSectionIds.isNotEmpty) {
      final allInstances = (await _db
          .from('sectioninstance')
          .select('sinstanceid')
          .inFilter('sectionofferingid', allSectionIds)) as List<dynamic>;
      totalSessionsEver = allInstances.length;
    }

    final enrolled = (await _db
        .from('sectionenrollment')
        .select('studentid, sectionofferingid')
        .inFilter('sectionofferingid', semSectionIds)) as List<dynamic>;

    final enrolledBySection = <String, Set<String>>{};
    for (final e in enrolled) {
      final sid = e['sectionofferingid'] as String;
      final stid = e['studentid'] as String;
      enrolledBySection.putIfAbsent(sid, () => {}).add(stid);
    }

    final uniqueStudents = <String>{};
    for (final e in enrolled) {
      uniqueStudents.add(e['studentid'] as String);
    }
    final semStudents = uniqueStudents.length;

    final instances = (await _db
        .from('sectioninstance')
        .select('sinstanceid, sectionofferingid, meetingdate, weeknumber')
        .inFilter('sectionofferingid', semSectionIds)) as List<dynamic>;

    final totalSemSessions = instances.length;

    final instancesBySection = <String, List<String>>{};
    for (final i in instances) {
      final sid = i['sectionofferingid'] as String;
      final iid = i['sinstanceid'] as String;
      instancesBySection.putIfAbsent(sid, () => []).add(iid);
    }

    double avgAttendance = 0;
    int scannedSessions = 0;

    if (totalSemSessions > 0 && semStudents > 0) {
      final iids = instances.map((i) => i['sinstanceid'] as String).toList();

      final attendance = (await _db
          .from('sectionattendance')
          .select('studentid, sinstanceid')
          .inFilter('sinstanceid', iids)
          .eq('ispresent', true)) as List<dynamic>;

      final instancesWithScans =
      attendance.map((a) => a['sinstanceid'] as String).toSet();
      scannedSessions = instancesWithScans.length;

      final presentByInstance = <String, int>{};
      for (final a in attendance) {
        final iid = a['sinstanceid'] as String;
        presentByInstance[iid] = (presentByInstance[iid] ?? 0) + 1;
      }

      double weightedSum = 0;
      int totalEnrolledInValidSections = 0;

      for (final sectionId in semSectionIds) {
        final allIids = instancesBySection[sectionId] ?? [];
        final scannedIids =
        allIids.where((iid) => instancesWithScans.contains(iid)).toList();
        final enrolledCount = enrolledBySection[sectionId]?.length ?? 0;

        if (scannedIids.isEmpty || enrolledCount == 0) continue;

        int presentTotal = 0;
        for (final iid in scannedIids) {
          presentTotal += presentByInstance[iid] ?? 0;
        }

        final rate =
            (presentTotal / (scannedIids.length * enrolledCount)) * 100;
        weightedSum += rate * enrolledCount;
        totalEnrolledInValidSections += enrolledCount;
      }

      avgAttendance = totalEnrolledInValidSections > 0
          ? weightedSum / totalEnrolledInValidSections
          : 0;
    }

    String? topStudent;
    if (totalSemSessions > 0 && semStudents > 0) {
      try {
        final iids = instances.map((i) => i['sinstanceid'] as String).toList();

        final attendance = (await _db
            .from('sectionattendance')
            .select('studentid')
            .inFilter('sinstanceid', iids)
            .eq('ispresent', true)) as List<dynamic>;

        final Map<String, int> counts = {};
        for (final a in attendance) {
          final sid = a['studentid'] as String;
          counts[sid] = (counts[sid] ?? 0) + 1;
        }

        final enrolledCounts = Map.fromEntries(
          counts.entries.where((e) => uniqueStudents.contains(e.key)),
        );

        if (enrolledCounts.isNotEmpty) {
          final topSid = enrolledCounts.entries
              .reduce((a, b) => a.value > b.value ? a : b)
              .key;

          final studentRow = await _db
              .from('student')
              .select('fullname')
              .eq('studentid', topSid)
              .maybeSingle();
          topStudent = studentRow?['fullname'] as String?;
        }
      } catch (e) {
        debugPrint('⚠️  top student error: $e');
      }
    }

    int deptCount = 1;
    try {
      final taRow = await _db
          .from('ta')
          .select('depcode')
          .eq('tasnn', taId)
          .maybeSingle();

      final depcode = taRow?['depcode'] as String?;
      if (depcode != null) {
        final deptTAs = (await _db
            .from('ta')
            .select('tasnn')
            .eq('depcode', depcode)) as List<dynamic>;
        deptCount = deptTAs.length;
      }
    } catch (e) {
      debugPrint('⚠️  dept lookup error: $e');
    }

    return _ProfileInsights(
      totalCoursesEverTaught: allUniqueCourses.length,
      totalStudentsEverTaught: totalStudentsEver,
      totalSessionsEverHeld: totalSessionsEver,
      semesterStudents: semStudents,
      semesterCourses: semUniqueCourses.length,
      semesterAvgAttendance: avgAttendance,
      semesterAvgGrade: 0,
      topCourseAttendanceRate: avgAttendance,
      topStudentName: topStudent,
      studentsPassedTotal: 0,
      deptFacultyCount: deptCount,
      scannedSessionsCount: scannedSessions,
      totalSessionsCount: totalSemSessions,
      isFromCache: false,
    );
  }

  _ProfileInsights _empty({bool isFromCache = false}) => _ProfileInsights(
    totalCoursesEverTaught: 0,
    totalStudentsEverTaught: 0,
    totalSessionsEverHeld: 0,
    semesterStudents: 0,
    semesterCourses: 0,
    semesterAvgAttendance: 0,
    semesterAvgGrade: 0,
    topCourseAttendanceRate: 0,
    studentsPassedTotal: 0,
    deptFacultyCount: 1,
    scannedSessionsCount: 0,
    totalSessionsCount: 0,
    isFromCache: isFromCache,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER ANIMATION WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class _ShimmerWidget extends StatefulWidget {
  final Widget child;
  final bool isDark;

  const _ShimmerWidget({required this.child, required this.isDark});

  @override
  State<_ShimmerWidget> createState() => _ShimmerWidgetState();
}

class _ShimmerWidgetState extends State<_ShimmerWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _animation = Tween<double>(begin: -2, end: 2).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return ShaderMask(
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(_animation.value - 1, 0),
              end: Alignment(_animation.value + 1, 0),
              colors: widget.isDark
                  ? [
                Colors.white.withOpacity(0.04),
                Colors.white.withOpacity(0.13),
                Colors.white.withOpacity(0.04),
              ]
                  : [
                const Color(0xFFE2E8F0),
                Colors.white,
                const Color(0xFFE2E8F0),
              ],
              stops: const [0.0, 0.5, 1.0],
            ).createShader(bounds);
          },
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OFFLINE INDICATOR WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class _OfflineIndicator extends StatelessWidget {
  final DateTime? cachedAt;
  final bool isDark;
  final ColorScheme colorScheme;

  const _OfflineIndicator({
    required this.cachedAt,
    required this.isDark,
    required this.colorScheme,
  });

  String _formatCachedTime() {
    if (cachedAt == null) return 'Cached data';

    final now = DateTime.now();
    final difference = now.difference(cachedAt!);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF854F0B).withOpacity(0.15)
            : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF854F0B).withOpacity(0.3),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF854F0B).withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.cloud_off_rounded,
              color: Color(0xFF854F0B),
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Offline Mode',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF854F0B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Showing cached data • ${_formatCachedTime()}',
                  style: TextStyle(
                    fontSize: 11,
                    color: const Color(0xFF854F0B).withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.sync_rounded,
            color: const Color(0xFF854F0B).withOpacity(0.5),
            size: 18,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TEACHER PROFILE SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class TeacherProfileScreen extends StatefulWidget {
  final String facultyName;
  final String facultyEmail;
  final String role;
  final String facultyId;
  final bool requireFirstRunTutorial;
  final Future<void> Function()? onFirstRunTutorialCompleted;
  final bool isVisibleForTutorial;

  const TeacherProfileScreen({
    super.key,
    required this.facultyName,
    required this.facultyEmail,
    required this.role,
    required this.facultyId,
    this.requireFirstRunTutorial = false,
    this.onFirstRunTutorialCompleted,
    this.isVisibleForTutorial = true,
  });

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen>
    with SingleTickerProviderStateMixin {
  final _embeddingService = FaceEmbeddingService();
  late final AnimationController _facePulseController;
  bool _hasFaceRegistered = false;
  bool _isCheckingFace = true;
  final GlobalKey _faceRegisterTargetKey = GlobalKey();
  final ScrollController _profileScrollController = ScrollController();
  bool _tutorialFlowStarted = false;
  bool _tutorialCompleted = false;
  bool _faceCoachVisible = false;
  int _faceCoachRetryCount = 0;
  bool _openingFaceRegistrationFromCoach = false;
  TutorialCoachMark? _faceFocusCoach;

  late _ProfileInsightsService _insightsService;
  _ProfileInsights? _insights;
  bool _loadingInsights = true;
  bool _isOffline = false;

  @override
  void initState() {
    super.initState();
    _facePulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _checkFaceRegistrationStatus();
    _initializeAndLoadInsights();
  }

  @override
  void didUpdateWidget(covariant TeacherProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isVisibleForTutorial &&
        widget.isVisibleForTutorial &&
        widget.requireFirstRunTutorial &&
        !_tutorialCompleted) {
      _maybeStartMandatoryTutorial();
    }
    if (!oldWidget.requireFirstRunTutorial &&
        widget.requireFirstRunTutorial &&
        widget.isVisibleForTutorial &&
        !_tutorialCompleted) {
      _tutorialFlowStarted = false;
      _maybeStartMandatoryTutorial();
    }
  }

  @override
  void dispose() {
    _facePulseController.dispose();
    _profileScrollController.dispose();
    _embeddingService.dispose();
    super.dispose();
  }

  void _initializeAndLoadInsights() {
    final connectivityService = context.read<ConnectivityService_>();
    _insightsService = _ProfileInsightsService(connectivityService);
    _isOffline = !connectivityService.isOnline;

    // Listen for connectivity changes - use connectionStatus instead of onlineStream
    connectivityService.connectionStatus.listen((isOnline) {
      if (mounted) {
        final wasOffline = _isOffline;
        setState(() => _isOffline = !isOnline);

        // Refresh data when coming back online
        if (wasOffline && isOnline) {
          _loadInsights();
        }
      }
    });

    _loadInsights();
  }

  Future<void> _checkFaceRegistrationStatus() async {
    try {
      final hasEmbedding =
      await _embeddingService.hasEmbedding(widget.facultyId);
      if (mounted) {
        setState(() {
          _hasFaceRegistered = hasEmbedding;
          _isCheckingFace = false;
        });
        _maybeStartMandatoryTutorial();
      }
    } catch (e) {
      debugPrint('[TeacherProfile] Error checking face embedding: $e');
      if (mounted) {
        setState(() => _isCheckingFace = false);
        _maybeStartMandatoryTutorial();
      }
    }
  }

  void _maybeStartMandatoryTutorial() {
    if (!widget.isVisibleForTutorial ||
        !widget.requireFirstRunTutorial ||
        _tutorialFlowStarted ||
        !mounted) {
      return;
    }
    if (_hasFaceRegistered) {
      _completeTutorialIfReady();
      return;
    }
    _tutorialFlowStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startFaceFocusCoachMark();
    });
  }

  Future<void> _completeTutorialIfReady() async {
    if (_tutorialCompleted) return;
    _tutorialCompleted = true;
    if (widget.onFirstRunTutorialCompleted != null) {
      await widget.onFirstRunTutorialCompleted!.call();
    }
    if (!mounted) return;
    _showSnackBar('Tutorial completed successfully!', isError: false);
  }

  Future<void> _startFaceFocusCoachMark() async {
    if (!mounted || _faceCoachVisible) return;
    if (_faceRegisterTargetKey.currentContext == null) {
      _tutorialFlowStarted = false;
      if (_faceCoachRetryCount < 8) {
        _faceCoachRetryCount++;
        Future.delayed(const Duration(milliseconds: 220), () {
          if (mounted) _maybeStartMandatoryTutorial();
        });
      }
      return;
    }
    await Scrollable.ensureVisible(
      _faceRegisterTargetKey.currentContext!,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: 0.55,
    );
    if (!mounted) return;
    _faceCoachRetryCount = 0;
    _faceCoachVisible = true;

    final coach = TutorialCoachMark(
      targets: [
        TargetFocus(
          identify: 'teacher_face_register_focus',
          keyTarget: _faceRegisterTargetKey,
          shape: ShapeLightFocus.RRect,
          radius: 16,
          enableTargetTab: true,
          enableOverlayTab: false,
          contents: [
            TargetContent(
              align: ContentAlign.top,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primaryBlue.withOpacity(0.2)),
                ),
                child: const Text(
                  'Face registration is required. Tap this button to continue onboarding.',
                  style: TextStyle(
                    color: Color(0xFF1E293B),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
      colorShadow: Colors.black,
      opacityShadow: 0.68,
      hideSkip: true,
      disableBackButton: true,
      pulseEnable: true,
      pulseAnimationDuration: const Duration(milliseconds: 760),
      onClickTarget: (_) async {
        _openingFaceRegistrationFromCoach = true;
        _faceFocusCoach?.finish();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (mounted) _openRegisterFace();
      },
      onFinish: () {
        _faceCoachVisible = false;
        final openedFromCoach = _openingFaceRegistrationFromCoach;
        _openingFaceRegistrationFromCoach = false;
        if (openedFromCoach) return;
        if (_hasFaceRegistered) {
          _completeTutorialIfReady();
        } else {
          _tutorialFlowStarted = false;
          Future.delayed(const Duration(milliseconds: 260), () {
            if (mounted) _maybeStartMandatoryTutorial();
          });
        }
      },
      onSkip: () => false,
    );
    _faceFocusCoach = coach;
    coach.show(context: context);
  }


  Future<void> _loadInsights() async {
    if (!mounted) return;

    setState(() => _loadingInsights = true);

    try {
      final insights =
      await _insightsService.fetch(widget.facultyId, widget.role);
      if (mounted) {
        setState(() {
          _insights = insights;
          _loadingInsights = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingInsights = false);
    }
  }

  Future<void> _refreshInsights() async {
    await _loadInsights();
    if (mounted && _insights != null && !_insights!.isFromCache) {
      _showSnackBar('Data refreshed', isError: false);
    }
  }

  Future<void> _openRegisterFace() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FacultyAddFaceScreen(
          facultyId: widget.facultyId,
          userType: widget.role == 'teacher_assistant' ? 'ta' : 'faculty',
          displayName: widget.facultyName,
        ),
      ),
    );
    if (result == true && mounted) {
      await _checkFaceRegistrationStatus();
      _showSnackBar('Face registered successfully!', isError: false);
      if (widget.requireFirstRunTutorial) {
        _completeTutorialIfReady();
      }
    } else if (widget.requireFirstRunTutorial && mounted) {
      _showSnackBar('Face registration is required to complete onboarding.',
          isError: true);
      _tutorialFlowStarted = false;
      Future.delayed(const Duration(milliseconds: 220), () {
        if (mounted) _maybeStartMandatoryTutorial();
      });
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Row(children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle,
            color: Colors.white,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ]),
        backgroundColor: isError ? AppColors.accentRed : AppColors.accentGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Container(
            width: 4,
            height: 24,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Profile',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
              letterSpacing: -0.5,
            ),
          ),
          if (_isOffline) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF854F0B).withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 14,
                    color: Color(0xFF854F0B),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Offline',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF854F0B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ]),
        elevation: 0,
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: false,
        actions: [
          if (!_loadingInsights && !_isOffline)
            IconButton(
              onPressed: _refreshInsights,
              icon: Icon(
                Icons.refresh_rounded,
                color: colorScheme.onSurface.withOpacity(0.6),
              ),
              tooltip: 'Refresh data',
            ),
          const ThemeToggleButton(
            key: ValueKey('teacher_profile_theme_toggle'),
          ),
          const LogoutButton(
            key: ValueKey('teacher_profile_logout_button'),
            showAsIcon: true,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: AnimatedGradientBackground(
        child: RefreshIndicator(
          onRefresh: _refreshInsights,
          color: AppColors.primaryBlue,
          child: SingleChildScrollView(
            controller: _profileScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
              // Show offline indicator if viewing cached data
              if (_insights != null && _insights!.isFromCache)
                _OfflineIndicator(
                  cachedAt: _insights!.cachedAt,
                  isDark: isDark,
                  colorScheme: colorScheme,
                ),
              ProfileHeaderWidget(
                facultyName: widget.facultyName,
                facultyEmail: widget.facultyEmail,
                role: widget.role,
                facultyId: widget.facultyId,
              ),
              const SizedBox(height: 28),
              _buildSectionTitle('Quick Actions', colorScheme),
              const SizedBox(height: 16),
              _buildQuickActionsGrid(context, colorScheme, isDark),
              const SizedBox(height: 32),
              _buildFaceRegistrationSection(theme, colorScheme, isDark),
              _buildSectionTitle('Settings', colorScheme),
              const SizedBox(height: 16),
              _buildSettingsCard(context, colorScheme, isDark),
              const SizedBox(height: 32),
              _buildLogoutButton(context, isDark),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SHIMMER HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  Widget _shimmerBox({
    required bool isDark,
    required double width,
    required double height,
    double radius = 10,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.09)
            : const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // IMPACT SUMMARY SHIMMER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildImpactSummaryShimmer(bool isDark) {
    return _ShimmerWidget(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner skeleton
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withOpacity(0.05)
                  : const Color(0xFFEEF2F7),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              _shimmerBox(isDark: isDark, width: 40, height: 40, radius: 10),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _shimmerBox(
                        isDark: isDark,
                        width: double.infinity,
                        height: 13,
                        radius: 6),
                    const SizedBox(height: 7),
                    _shimmerBox(
                        isDark: isDark, width: 180, height: 13, radius: 6),
                  ],
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          // 3 stat cards
          Row(children: [
            Expanded(child: _buildStatCardShimmer(isDark)),
            const SizedBox(width: 10),
            Expanded(child: _buildStatCardShimmer(isDark)),
            const SizedBox(width: 10),
            Expanded(child: _buildStatCardShimmer(isDark)),
          ]),
        ],
      ),
    );
  }

  Widget _buildStatCardShimmer(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.05)
            : const Color(0xFFF6F8FA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _shimmerBox(isDark: isDark, width: 30, height: 30, radius: 8),
          const SizedBox(height: 10),
          _shimmerBox(isDark: isDark, width: 48, height: 22, radius: 6),
          const SizedBox(height: 6),
          _shimmerBox(
              isDark: isDark, width: double.infinity, height: 10, radius: 5),
          const SizedBox(height: 4),
          _shimmerBox(isDark: isDark, width: 36, height: 10, radius: 5),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SEMESTER SHIMMER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSemesterShimmer(bool isDark, ColorScheme colorScheme) {
    final bg = isDark ? colorScheme.surface : Colors.white;
    final dividerColor =
    isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFE2E8F0);

    return _ShimmerWidget(
      isDark: isDark,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withOpacity(0.08)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.06 : 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            // ── Top row: 2 stat boxes ─────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: _buildSemStatShimmer(isDark)),
                const SizedBox(width: 12),
                Expanded(child: _buildSemStatShimmer(isDark)),
              ]),
            ),

            Divider(height: 1, color: dividerColor),

            // ── Attendance bar section ────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _shimmerBox(
                              isDark: isDark,
                              width: 155,
                              height: 14,
                              radius: 6),
                          const SizedBox(height: 6),
                          _shimmerBox(
                              isDark: isDark,
                              width: 115,
                              height: 10,
                              radius: 5),
                        ],
                      ),
                      _shimmerBox(
                          isDark: isDark, width: 54, height: 30, radius: 10),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _shimmerBox(
                    isDark: isDark,
                    width: double.infinity,
                    height: 8,
                    radius: 6,
                  ),
                  const SizedBox(height: 10),
                  _shimmerBox(isDark: isDark, width: 195, height: 11, radius: 5),
                ],
              ),
            ),

            Divider(height: 1, color: dividerColor),

            // ── Achievement rows ──────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(children: [
                _buildAchievementRowShimmer(isDark),
                const SizedBox(height: 10),
                _buildAchievementRowShimmer(isDark),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSemStatShimmer(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.06)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(children: [
        _shimmerBox(isDark: isDark, width: 38, height: 38, radius: 10),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _shimmerBox(isDark: isDark, width: 38, height: 20, radius: 5),
              const SizedBox(height: 6),
              _shimmerBox(
                  isDark: isDark,
                  width: double.infinity,
                  height: 10,
                  radius: 5),
              const SizedBox(height: 4),
              _shimmerBox(isDark: isDark, width: 52, height: 10, radius: 5),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildAchievementRowShimmer(bool isDark) {
    return Row(children: [
      _shimmerBox(isDark: isDark, width: 24, height: 24, radius: 6),
      const SizedBox(width: 10),
      Expanded(
        child: _shimmerBox(
            isDark: isDark, width: double.infinity, height: 13, radius: 6),
      ),
    ]);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TEACHING IMPACT SUMMARY
  // ─────────────────────────────────────────────────────────────────────────

  // ignore: unused_element
  Widget _buildImpactSummary(
      ThemeData theme, ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(' Your Teaching Impact', colorScheme),
        const SizedBox(height: 16),
        if (_loadingInsights)
          _buildImpactSummaryShimmer(isDark)
        else if (_insights == null ||
            (_insights!.totalCoursesEverTaught == 0 &&
                _insights!.totalStudentsEverTaught == 0))
          _buildNoDataCard(
            colorScheme,
            isDark,
            _isOffline
                ? 'No cached data available. Connect to internet to load insights.'
                : 'Start teaching sessions to see your impact stats!',
          )
        else ...[
            _buildImpactBanner(colorScheme, isDark),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: _buildImpactStat(
                    emoji: ' ',
                    value: _formatNumber(_insights!.totalStudentsEverTaught),
                    label: 'Students\nReached',
                    color: const Color(0xFF1D4ED8),
                    isDark: isDark,
                  )),
              const SizedBox(width: 10),
              Expanded(
                  child: _buildImpactStat(
                    emoji: ' ',
                    value: '${_insights!.totalCoursesEverTaught}',
                    label: 'Courses\nTaught',
                    color: const Color(0xFF2563EB),
                    isDark: isDark,
                  )),
              const SizedBox(width: 10),
              Expanded(
                  child: _buildImpactStat(
                    emoji: ' ',
                    value: '${_insights!.totalSessionsEverHeld}',
                    label: 'Sessions\nHeld',
                    color: const Color(0xFF3B82F6),
                    isDark: isDark,
                  )),
            ]),
          ],
      ],
    );
  }

  Widget _buildImpactBanner(ColorScheme colorScheme, bool isDark) {
    final students = _insights!.totalStudentsEverTaught;
    String emoji, message;

    if (students >= 500) {
      emoji = ' ';
      message =
      'You\'ve impacted $students students across your career — legendary';
    } else if (students >= 200) {
      emoji = ' ';
      message = '$students students have learned from you — incredible!';
    } else if (students >= 50) {
      emoji = ' ';
      message = 'You\'ve shaped $students students\' journeys so far!';
    } else if (students > 0) {
      emoji = ' ';
      message =
      'Every great teacher starts somewhere — $students students and growing!';
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
            const Color(0xFF1D4ED8).withOpacity(0.22),
            const Color(0xFF2563EB).withOpacity(0.14),
          ]
              : [const Color(0xFFEAF2FF), const Color(0xFFEFF4FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1D4ED8).withOpacity(0.2)),
      ),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 28)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                  height: 1.4,
                ),
              ),
              if (_insights!.isFromCache) ...[
                const SizedBox(height: 4),
                Text(
                  'Last updated: ${_formatLastUpdate()}',
                  style: TextStyle(
                    fontSize: 10,
                    color: colorScheme.onSurface.withOpacity(0.4),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ]),
    );
  }

  String _formatLastUpdate() {
    if (_insights?.cachedAt == null) return 'Unknown';

    final now = DateTime.now();
    final difference = now.difference(_insights!.cachedAt!);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes} minutes ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours} hours ago';
    } else {
      return '${difference.inDays} days ago';
    }
  }

  Widget _buildImpactStat({
    required String emoji,
    required String value,
    required String label,
    required Color color,
    required bool isDark,
  }) {
    final bg =
    isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF6F8FA);
    final border =
    isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: color,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              height: 1.35,
              color: isDark
                  ? Colors.white.withOpacity(0.5)
                  : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SEMESTER HIGHLIGHTS
  // ─────────────────────────────────────────────────────────────────────────

  // ignore: unused_element
  Widget _buildSemesterHighlights(
      ThemeData theme, ColorScheme colorScheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(' This Semester', colorScheme),
        const SizedBox(height: 16),
        if (_loadingInsights)
          _buildSemesterShimmer(isDark, colorScheme)
        else if (_insights == null || _insights!.semesterCourses == 0)
          _buildNoDataCard(
            colorScheme,
            isDark,
            _isOffline
                ? 'No cached semester data. Connect to internet to load.'
                : 'Semester data will show up here once you start your courses.',
          )
        else
          _buildSemesterCard(colorScheme, isDark),
      ],
    );
  }

  Widget _buildSemesterCard(ColorScheme colorScheme, bool isDark) {
    final ins = _insights!;
    final bg = isDark ? colorScheme.surface : Colors.white;
    final border =
    isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0);

    Color attendanceColor;
    if (ins.semesterAvgAttendance >= 85) {
      attendanceColor = const Color(0xFF1D4ED8);
    } else if (ins.semesterAvgAttendance >= 70) {
      attendanceColor = const Color(0xFF2563EB);
    } else {
      attendanceColor = const Color(0xFF3B82F6);
    }

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(isDark ? 0.05 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(
                  child: _buildSemStat(
                    icon: Icons.groups_rounded,
                    value: '${ins.semesterStudents}',
                    label: 'Students this semester',
                    color: const Color(0xFF1D4ED8),
                    isDark: isDark,
                  )),
              const SizedBox(width: 12),
              Expanded(
                  child: _buildSemStat(
                    icon: Icons.menu_book_rounded,
                    value: '${ins.semesterCourses}',
                    label: widget.role == 'teacher_assistant'
                        ? 'Courses this sem.'
                        : 'Courses this semester',
                    color: const Color(0xFF2563EB),
                    isDark: isDark,
                  )),
            ]),
          ),

          Divider(
            height: 1,
            color:
            isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFE2E8F0),
          ),

          if (ins.semesterAvgAttendance > 0)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Average Attendance Rate',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          if (ins.scannedSessionsCount > 0 &&
                              ins.totalSessionsCount > 0 &&
                              ins.scannedSessionsCount < ins.totalSessionsCount)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Based on ${ins.scannedSessionsCount} of '
                                    '${ins.totalSessionsCount} sessions tracked',
                                style: TextStyle(
                                  fontSize: 10,
                                  color:
                                  colorScheme.onSurface.withOpacity(0.4),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: attendanceColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${ins.semesterAvgAttendance.toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: attendanceColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ins.semesterAvgAttendance / 100,
                      minHeight: 8,
                      backgroundColor: isDark
                          ? Colors.white.withOpacity(0.08)
                          : const Color(0xFFE2E8F0),
                      valueColor:
                      AlwaysStoppedAnimation<Color>(attendanceColor),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    ins.scannedSessionsCount < ins.totalSessionsCount
                        ? ' ${ins.totalSessionsCount - ins.scannedSessionsCount} '
                        'sessions haven\'t been tracked yet'
                        : ins.semesterAvgAttendance >= 85
                        ? '✅ Excellent engagement — students love your class!'
                        : ins.semesterAvgAttendance >= 70
                        ? '👍 Good attendance — keep it up!'
                        : '⚠️ Some students might need extra encouragement',
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurface.withOpacity(0.5),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),

          if (ins.semesterAvgGrade > 0 &&
              widget.role != 'teacher_assistant') ...[
            Divider(
              height: 1,
              color: isDark
                  ? Colors.white.withOpacity(0.06)
                  : const Color(0xFFE2E8F0),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.grade_rounded,
                      color: Color(0xFF1D4ED8), size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Average Grade',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurface.withOpacity(0.5),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${ins.semesterAvgGrade.toStringAsFixed(1)} / 100',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
                  ),
                ),
                if (ins.studentsPassedTotal > 0)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${ins.studentsPassedTotal}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                      Text(
                        'passed',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface.withOpacity(0.45),
                        ),
                      ),
                    ],
                  ),
              ]),
            ),
          ],

          if (ins.topCourseByAttendance != null ||
              ins.topStudentName != null) ...[
            Divider(
              height: 1,
              color: isDark
                  ? Colors.white.withOpacity(0.06)
                  : const Color(0xFFE2E8F0),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(children: [
                if (ins.topCourseByAttendance != null)
                  _buildAchievementRow(
                    icon: ' ',
                    label: 'Best attended course',
                    value:
                    '${ins.topCourseByAttendance} · ${ins.topCourseAttendanceRate.toStringAsFixed(0)}%',
                    colorScheme: colorScheme,
                  ),
                if (ins.topStudentName != null) ...[
                  const SizedBox(height: 8),
                  _buildAchievementRow(
                    icon: ' ',
                    label: 'Most present student',
                    value: ins.topStudentName!,
                    colorScheme: colorScheme,
                  ),
                ],
              ]),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSemStat({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(isDark ? 0.12 : 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  color: color,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  height: 1.3,
                  color: isDark
                      ? Colors.white.withOpacity(0.5)
                      : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildAchievementRow({
    required String icon,
    required String label,
    required String value,
    required ColorScheme colorScheme,
  }) {
    return Row(children: [
      Text(icon, style: const TextStyle(fontSize: 16)),
      const SizedBox(width: 10),
      Expanded(
        child: RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: '$label: ',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurface.withOpacity(0.5),
                ),
              ),
              TextSpan(
                text: value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF185FA5),
                ),
              ),
            ],
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ]);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  String _formatNumber(int n) {
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }

  Widget _buildNoDataCard(
      ColorScheme colorScheme, bool isDark, String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.04)
            : const Color(0xFFF6F8FA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.06)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(children: [
        Icon(
          _isOffline ? Icons.cloud_off_rounded : Icons.insights_rounded,
          size: 32,
          color: colorScheme.onSurface.withOpacity(0.2),
        ),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: colorScheme.onSurface.withOpacity(0.4),
          ),
        ),
        if (_isOffline) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _refreshInsights,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primaryBlue,
            ),
          ),
        ],
      ]),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FACE REGISTRATION SECTION
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildFaceRegistrationSection(
      ThemeData theme, ColorScheme colorScheme, bool isDark) {
    final needsOnboardingFace =
        widget.requireFirstRunTutorial && !_hasFaceRegistered;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Row(children: [
            Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Face Recognition',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
                letterSpacing: -0.3,
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        if (needsOnboardingFace)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.accentRed.withOpacity(0.11),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.accentRed.withOpacity(0.45)),
            ),
            child: Text(
              'Onboarding pending: face registration is required to finish setup.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.accentRed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (_isCheckingFace)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? colorScheme.surface : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border:
              Border.all(color: AppColors.primaryBlue.withOpacity(0.1)),
            ),
            child: Row(children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: colorScheme.primary),
              ),
              const SizedBox(width: 14),
              Text(
                'Checking face registration...',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colorScheme.onSurface.withOpacity(0.6)),
              ),
            ]),
          )
        else if (_hasFaceRegistered)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.accentGreen.withOpacity(0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.accentGreen.withOpacity(0.4),
                width: 1.5,
              ),
            ),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.accentGreen.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.check_circle_rounded,
                    color: AppColors.accentGreen, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Face Registered',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.accentGreen,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Offline face verification is active on this device',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colorScheme.onSurface.withOpacity(0.6)),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: _faceRegisterTargetKey,
                onPressed: _openRegisterFace,
                icon: Icon(
                  Icons.refresh_rounded,
                  color: AppColors.accentGreen.withOpacity(0.7),
                  size: 20,
                ),
                tooltip: 'Re-register face',
              ),
            ]),
          )
        else
          AnimatedBuilder(
            animation: _facePulseController,
            builder: (_, __) {
              final needsGlow = needsOnboardingFace;
              final t = _facePulseController.value;
              final blur = 12 + (t * 8);
              final spread = 1.2 + (t * 2.0);
              final buttonScale = 1 + (t * 0.03);
              final buttonLift = -2.0 - (t * 3.0);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Transform.translate(
                    offset: Offset(0, buttonLift),
                    child: Transform.scale(
                      scale: buttonScale,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: needsGlow
                              ? [
                                  BoxShadow(
                                    color: AppColors.primaryBlue.withOpacity(0.24),
                                    blurRadius: blur,
                                    spreadRadius: spread,
                                  ),
                                ]
                              : const [],
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            key: _faceRegisterTargetKey,
                            onPressed: _openRegisterFace,
                            icon: const Icon(Icons.face_retouching_natural_rounded),
                            label: const Text(
                              'Register Face for Login',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16)),
                              side: BorderSide(color: AppColors.primaryBlue, width: 2),
                              foregroundColor: AppColors.primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            _hasFaceRegistered
                ? 'Your face data is stored only on this device'
                : 'Register your face to enable biometric login on this device.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface.withOpacity(0.45),
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION TITLE
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSectionTitle(String title, ColorScheme colorScheme) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
            letterSpacing: -0.3,
          ),
        ),
      ]),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // QUICK ACTIONS GRID
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildQuickActionsGrid(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      childAspectRatio: 1.25,
      children: [
        _buildActionCard(
          context: context,
          icon: Icons.edit_calendar_rounded,
          title: 'Manual\nAttendance',
          gradient: LinearGradient(colors: [
            AppColors.primaryBlue.withOpacity(isDark ? 0.25 : 0.12),
            AppColors.accentPurple.withOpacity(isDark ? 0.15 : 0.08),
          ]),
          iconColor: AppColors.primaryBlue,
          isDark: isDark,
          onTap: () => _navigateToManualAttendance(context),
        ),
        _buildActionCard(
          context: context,
          icon: Icons.grade_rounded,
          title: 'Manual\nGrades',
          gradient: LinearGradient(colors: [
            AppColors.secondaryBlue.withOpacity(isDark ? 0.25 : 0.12),
            AppColors.accentCyan.withOpacity(isDark ? 0.15 : 0.08),
          ]),
          iconColor: AppColors.secondaryBlue,
          isDark: isDark,
          onTap: () => _navigateToManualGrades(context),
        ),
        if (widget.role == 'faculty')
          _buildActionCard(
            context: context,
            icon: Icons.supervisor_account_rounded,
            title: 'Teacher\nAssistants',
            gradient: LinearGradient(colors: [
              AppColors.accentPurple.withOpacity(isDark ? 0.25 : 0.12),
              AppColors.accentCyan.withOpacity(isDark ? 0.15 : 0.08),
            ]),
            iconColor: AppColors.accentPurple,
            isDark: isDark,
            onTap: () => _navigateToTeacherAssistants(context),
          ),
        _buildActionCard(
          context: context,
          icon: Icons.analytics_rounded,
          title: 'Statistics',
          gradient: LinearGradient(colors: [
            AppColors.accentGreen.withOpacity(isDark ? 0.25 : 0.12),
            AppColors.accentCyan.withOpacity(isDark ? 0.15 : 0.08),
          ]),
          iconColor: AppColors.accentGreen,
          isDark: isDark,
          onTap: () => _navigateToStatistics(context),
        ),
      ],
    );
  }

  Widget _buildActionCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required Gradient gradient,
    required Color iconColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: iconColor.withOpacity(0.3), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: iconColor.withOpacity(0.15),
                blurRadius: 15,
                offset: const Offset(0, 6),
              )
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(isDark ? 0.3 : 0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: iconColor, size: 28),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: iconColor,
                  height: 1.2,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SETTINGS CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSettingsCard(
      BuildContext context, ColorScheme colorScheme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(isDark ? 0.1 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          )
        ],
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.1)),
      ),
      child: Column(children: [
        _buildSettingsTile(
          icon: Icons.notifications_rounded,
          title: 'Notifications',
          subtitle: 'Manage notification preferences',
          color: AppColors.secondaryBlue,
          colorScheme: colorScheme,
          isDark: isDark,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NotificationsSettingsScreen(
                userId: widget.facultyId,
                userType: widget.role,
              ),
            ),
          ),
        ),
        Divider(
            height: 1, color: colorScheme.outline.withOpacity(0.15), indent: 70),
        _buildSettingsTile(
          icon: Icons.security_rounded,
          title: 'Privacy & Security',
          subtitle: 'Manage your account security',
          color: AppColors.primaryBlue,
          colorScheme: colorScheme,
          isDark: isDark,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PrivacySecurityScreen(
                userId: widget.facultyId,
                userType: widget.role,
              ),
            ),
          ),
        ),
        if (widget.role == 'faculty') ...[
          Divider(
              height: 1,
              color: colorScheme.outline.withOpacity(0.15),
              indent: 70),
          _buildSettingsTile(
            icon: Icons.analytics_outlined,
            title: 'Prediction weights',
            subtitle: 'Customize weights for your courses',
            color: AppColors.accentPurple,
            colorScheme: colorScheme,
            isDark: isDark,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PredictionSettingsScreen(
                  facultyId: widget.facultyId,
                  role: widget.role,
                ),
              ),
            ),
          ),
        ],
        Divider(
            height: 1, color: colorScheme.outline.withOpacity(0.15), indent: 70),
        _buildSettingsTile(
          icon: Icons.help_outline_rounded,
          title: 'Help & Support',
          subtitle: 'Get help or contact support',
          color: AppColors.accentGreen,
          colorScheme: colorScheme,
          isDark: isDark,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
          ),
        ),
      ]),
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required ColorScheme colorScheme,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      leading: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(isDark ? 0.2 : 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 12,
          color: colorScheme.onSurface.withOpacity(0.6),
        ),
      ),
      trailing: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colorScheme.onSurface.withOpacity(0.05),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          Icons.chevron_right_rounded,
          color: colorScheme.onSurface.withOpacity(0.5),
          size: 20,
        ),
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context, bool isDark) {
    return const LogoutButton(showAsIcon: false);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // NAVIGATION
  // ─────────────────────────────────────────────────────────────────────────

  void _navigateToManualAttendance(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ManualAttendanceScreen(
          facultyId: widget.facultyId,
          role: widget.role,
        ),
      ),
    );
  }

  void _navigateToManualGrades(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ManualGradeEntryScreen(
          facultyId: widget.facultyId,
          role: widget.role,
        ),
      ),
    );
  }

  void _navigateToTeacherAssistants(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<TeacherAssistantCubit>(),
          child: const TeacherAssistantListScreen(),
        ),
      ),
    );
  }

  void _navigateToStatistics(BuildContext context) {
    final connectivity = context.read<ConnectivityService_>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => StatisticsCubit(connectivity),
          child: StatisticsScreen(
            facultyId: widget.facultyId,
            role: widget.role,
            instructorName: widget.facultyName,
          ),
        ),
      ),
    );
  }
}