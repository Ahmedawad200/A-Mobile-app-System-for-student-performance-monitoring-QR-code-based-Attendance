import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../offlline scan QR/ConnectivityService.dart';
import '../../services/teacher_offline_cache.dart';
import '../../../shared/utils/error_messages.dart';
import 'Statistics datasource.dart';

class StatisticsCubit extends Cubit<StatisticsState> {
  final StatisticsDataSource _dataSource = StatisticsDataSource();
  final ConnectivityService_? _connectivity;

  // ─── Track the currently selected offeringId independently of BLoC state ───
  // This is needed so getAbsentStudentsForWeek always has the correct offeringId
  // even when the state transitions to StatisticsComparisonLoaded.
  String? _currentOfferingId;

  StatisticsCubit([ConnectivityService_? connectivity])
      : _connectivity = connectivity,
        super(StatisticsInitial());

  // ─────────────────────────────────────────────────────────────────────────────
  // LOAD SUMMARY
  // ─────────────────────────────────────────────────────────────────────────────

  Future<void> loadSummary(
      String facultyId,
      String role, {
        String? semester,
      }) async {
    emit(StatisticsLoading());

    String? semesterPart;
    String? academicYearPart;
    if (semester != null) {
      final parts = semester.split(' - ');
      if (parts.length == 2) {
        academicYearPart = parts[0].trim();
        semesterPart = parts[1].trim();
      }
    }

    try {
      final summary = await _dataSource.getSummaryStats(
        facultyId,
        role,
        semester: semesterPart,
        academicYear: academicYearPart,
      );

      final courses = await _dataSource.getCourses(
        facultyId,
        role,
        semester: semesterPart,
        academicYear: academicYearPart,
      );

      final previousSemesterData = await _dataSource.getPreviousSemesterStats(
        facultyId,
        role,
        academicYearPart ?? '2024',
        semesterPart ?? 'FALL',
      );

      await TeacherOfflineCache.cacheStatisticsSummary(
          facultyId, summary, courses);

      emit(StatisticsSummaryLoaded(
        totalStudents: (summary['totalStudents'] as num).toInt(),
        totalSessions: (summary['totalSessions'] as num).toInt(),
        attendanceRate:
        (summary['attendanceRate'] as num).toDouble().clamp(0.0, 100.0),
        avgGradePoint: (summary['avgGradePoint'] as num).toDouble(),
        courses: courses,
        previousSemesterData: previousSemesterData,
        isFromCache: false,
      ));
      return;
    } catch (e) {
      debugPrint('Online load failed: $e');
    }

    // Fallback to cached summary whenever network load fails.
    // This keeps the screen usable even when connectivity is flaky.
    try {
      final cached =
          await TeacherOfflineCache.getCachedStatisticsSummary(facultyId);
      if (cached != null) {
        final summary = cached['summary'] as Map<String, dynamic>?;
        final coursesRaw = cached['courses'] as List?;

        if (summary != null) {
          final courses = <Map<String, dynamic>>[];
          if (coursesRaw != null) {
            for (final e in coursesRaw) {
              if (e is Map<String, dynamic>) courses.add(e);
            }
          }

          emit(StatisticsSummaryLoaded(
            totalStudents: (summary['totalStudents'] as num?)?.toInt() ?? 0,
            totalSessions: (summary['totalSessions'] as num?)?.toInt() ?? 0,
            attendanceRate:
                (summary['attendanceRate'] as num?)?.toDouble() ?? 0.0,
            avgGradePoint:
                (summary['avgGradePoint'] as num?)?.toDouble() ?? 0.0,
            courses: courses,
            previousSemesterData: null,
            isFromCache: true,
          ));
          return;
        }
      }
    } catch (cacheError) {
      debugPrint('Cache fallback failed: $cacheError');
    }

    emit(StatisticsError(ErrorMessages.offlineEmptySubtitle('statistics')));
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // LOAD COURSE DETAILS
  // ─────────────────────────────────────────────────────────────────────────────

  Future<void> loadCourseDetails(
      String facultyId,
      String role,
      String offeringId,
      String courseName, {
        required int totalStudents,
        required int totalSessions,
        required double attendanceRate,
        required double avgGradePoint,
        required List<Map<String, dynamic>> courses,
      }) async {
    // Always track the current offeringId so absent-student queries work
    _currentOfferingId = offeringId;
    emit(StatisticsCourseLoading(
      totalStudents: totalStudents,
      totalSessions: totalSessions,
      attendanceRate: attendanceRate,
      avgGradePoint: avgGradePoint,
      courses: courses,
      selectedCourseId: offeringId,
    ));

    final conn = _connectivity;
    final isOnline = conn != null && await conn.isConnected();

    if (!isOnline) {
      final cached =
      await TeacherOfflineCache.getCachedStatisticsCourseDetails(
          facultyId, offeringId);
      if (cached != null) {
        final weekly = _parseListMap(cached['weeklyAttendance']);
        final heatmap = _parseListMap(cached['attendanceHeatmap']);

        final gradeDistRaw =
        cached['gradeDistribution'] as Map<String, dynamic>?;
        final gradeDistribution = <String, int>{};
        if (gradeDistRaw != null) {
          for (final e in gradeDistRaw.entries) {
            final v = e.value;
            if (v is num) gradeDistribution[e.key] = v.toInt();
          }
        }

        final scoresRaw = cached['averageScores'] as Map<String, dynamic>?;
        final averageScores = <String, double>{};
        if (scoresRaw != null) {
          for (final e in scoresRaw.entries) {
            final v = e.value;
            if (v is num) averageScores[e.key] = v.toDouble();
          }
        }

        final atRisk = _parseListMap(cached['atRiskStudents']);
        emit(StatisticsCourseLoaded(
          totalStudents: totalStudents,
          totalSessions: totalSessions,
          attendanceRate: attendanceRate,
          avgGradePoint: avgGradePoint,
          courses: courses,
          selectedCourseId: offeringId,
          selectedCourseName: courseName,
          weeklyAttendance: weekly,
          attendanceHeatmap: heatmap,
          gradeDistribution: gradeDistribution,
          averageScores: averageScores,
          atRiskStudents: atRisk,
          isFromCache: true,
        ));
        return;
      }
      emit(StatisticsError(
          ErrorMessages.offlineEmptySubtitle('course details')));
      return;
    }

    try {
      final results = await Future.wait([
        _dataSource.getWeeklyAttendance(offeringId, role),
        _dataSource.getAttendanceHeatmap(offeringId, role),
        role == 'faculty'
            ? _dataSource.getGradeDistribution(offeringId)
            : Future.value(<String, int>{}),
        role == 'faculty'
            ? _dataSource.getAverageScores(offeringId)
            : Future.value(<String, double>{}),
        _dataSource.getAtRiskStudents(offeringId, role),
      ]);

      final weekly = results[0] as List<Map<String, dynamic>>;
      final heatmap = results[1] as List<Map<String, dynamic>>;
      final gradeDistribution = results[2] as Map<String, int>;
      final avgScores = results[3] as Map<String, double>;
      final atRisk = results[4] as List<Map<String, dynamic>>;

      await TeacherOfflineCache.cacheStatisticsCourseDetails(
        facultyId,
        offeringId,
        weeklyAttendance: weekly,
        attendanceHeatmap: heatmap,
        gradeDistribution: gradeDistribution,
        averageScores: avgScores,
        atRiskStudents: atRisk,
      );

      emit(StatisticsCourseLoaded(
        totalStudents: totalStudents,
        totalSessions: totalSessions,
        attendanceRate: attendanceRate,
        avgGradePoint: avgGradePoint,
        courses: courses,
        selectedCourseId: offeringId,
        selectedCourseName: courseName,
        weeklyAttendance: weekly,
        attendanceHeatmap: heatmap,
        gradeDistribution: gradeDistribution,
        averageScores: avgScores,
        atRiskStudents: atRisk,
        isFromCache: false,
      ));
    } catch (e) {
      // Network failed while loading details: try cached course details first.
      final cached = await TeacherOfflineCache.getCachedStatisticsCourseDetails(
        facultyId,
        offeringId,
      );
      if (cached != null) {
        final weekly = _parseListMap(cached['weeklyAttendance']);
        final heatmap = _parseListMap(cached['attendanceHeatmap']);

        final gradeDistRaw =
            cached['gradeDistribution'] as Map<String, dynamic>?;
        final gradeDistribution = <String, int>{};
        if (gradeDistRaw != null) {
          for (final entry in gradeDistRaw.entries) {
            final value = entry.value;
            if (value is num) gradeDistribution[entry.key] = value.toInt();
          }
        }

        final scoresRaw = cached['averageScores'] as Map<String, dynamic>?;
        final averageScores = <String, double>{};
        if (scoresRaw != null) {
          for (final entry in scoresRaw.entries) {
            final value = entry.value;
            if (value is num) averageScores[entry.key] = value.toDouble();
          }
        }

        final atRisk = _parseListMap(cached['atRiskStudents']);
        emit(StatisticsCourseLoaded(
          totalStudents: totalStudents,
          totalSessions: totalSessions,
          attendanceRate: attendanceRate,
          avgGradePoint: avgGradePoint,
          courses: courses,
          selectedCourseId: offeringId,
          selectedCourseName: courseName,
          weeklyAttendance: weekly,
          attendanceHeatmap: heatmap,
          gradeDistribution: gradeDistribution,
          averageScores: averageScores,
          atRiskStudents: atRisk,
          isFromCache: true,
        ));
        return;
      }

      emit(StatisticsError(ErrorMessages.toUserMessage(e.toString())));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // COMPARISON
  // ─────────────────────────────────────────────────────────────────────────────

  Future<void> loadComparisonCourses(
      String facultyId, String role, List<String> offeringIds) async {
    try {
      final comparisonData =
      await _dataSource.getComparisonWeeklyAttendance(offeringIds, role);
      emit(StatisticsComparisonLoaded(comparisonData: comparisonData));
    } catch (e) {
      debugPrint('Error loading comparison courses: $e');
      // Don't emit an error state here — the UI stays on the cached course view.
      // Just silently fail so the screen doesn't blank out.
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STUDENT DRILL-DOWN
  // ─────────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getStudentDetails(
      String facultyId,
      String role,
      String offeringId,
      String studentId,
      ) async {
    try {
      return await _dataSource.getStudentDetails(offeringId, role, studentId);
    } catch (e) {
      debugPrint('Error getting student details: $e');
      return {};
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ABSENT STUDENTS FOR WEEK
  // ─────────────────────────────────────────────────────────────────────────────

  /// Returns the list of absent students for a given week number.
  ///
  /// The offeringId is resolved in this priority order:
  ///   1. The cubit's internally tracked [_currentOfferingId] (always up-to-date,
  ///      even when state is StatisticsComparisonLoaded).
  ///   2. The selectedCourseId from StatisticsCourseLoaded state.
  ///   3. The selectedCourseId from StatisticsCourseLoading state (fallback).
  Future<List<Map<String, dynamic>>> getAbsentStudentsForWeek(
      int weekNumber, String role) async {
    // Prefer the internally tracked id — it survives state transitions
    String? offeringId = _currentOfferingId;

    // Fallback to reading from current BLoC state if needed
    if (offeringId == null) {
      final currentState = state;
      if (currentState is StatisticsCourseLoaded) {
        offeringId = currentState.selectedCourseId;
      } else if (currentState is StatisticsCourseLoading) {
        offeringId = currentState.selectedCourseId;
      }
    }

    if (offeringId == null) {
      debugPrint('getAbsentStudentsForWeek: no offeringId available');
      return [];
    }

    try {
      return await _dataSource.getAbsentStudentsForWeek(
          offeringId, role, weekNumber);
    } catch (e) {
      debugPrint('Error getting absent students: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // AVAILABLE SEMESTERS
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<String>> getAvailableSemesters(
      String facultyId, String role) async {
    return await _dataSource.getAvailableSemesters(facultyId, role);
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────────

  static List<Map<String, dynamic>> _parseListMap(dynamic value) {
    if (value == null) return [];
    if (value is! List) return [];
    final list = <Map<String, dynamic>>[];
    for (final e in value) {
      if (e is Map<String, dynamic>) list.add(e);
    }
    return list;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STATES
// ─────────────────────────────────────────────────────────────────────────────

abstract class StatisticsState {}

class StatisticsInitial extends StatisticsState {}

class StatisticsLoading extends StatisticsState {}

class StatisticsSummaryLoaded extends StatisticsState {
  final int totalStudents;
  final int totalSessions;
  final double attendanceRate;
  final double avgGradePoint;
  final List<Map<String, dynamic>> courses;
  final Map<String, dynamic>? previousSemesterData;
  final bool isFromCache;

  StatisticsSummaryLoaded({
    required this.totalStudents,
    required this.totalSessions,
    required this.attendanceRate,
    required this.avgGradePoint,
    required this.courses,
    this.previousSemesterData,
    this.isFromCache = false,
  });
}

class StatisticsCourseLoading extends StatisticsState {
  final int totalStudents;
  final int totalSessions;
  final double attendanceRate;
  final double avgGradePoint;
  final List<Map<String, dynamic>> courses;
  final String selectedCourseId;

  StatisticsCourseLoading({
    required this.totalStudents,
    required this.totalSessions,
    required this.attendanceRate,
    required this.avgGradePoint,
    required this.courses,
    required this.selectedCourseId,
  });
}

class StatisticsCourseLoaded extends StatisticsState {
  final int totalStudents;
  final int totalSessions;
  final double attendanceRate;
  final double avgGradePoint;
  final List<Map<String, dynamic>> courses;
  final String selectedCourseId;
  final String selectedCourseName;
  final List<Map<String, dynamic>> weeklyAttendance;
  final List<Map<String, dynamic>> attendanceHeatmap;
  final Map<String, int> gradeDistribution;
  final Map<String, double> averageScores;
  final List<Map<String, dynamic>> atRiskStudents;
  final bool isFromCache;

  StatisticsCourseLoaded({
    required this.totalStudents,
    required this.totalSessions,
    required this.attendanceRate,
    required this.avgGradePoint,
    required this.courses,
    required this.selectedCourseId,
    required this.selectedCourseName,
    required this.weeklyAttendance,
    required this.attendanceHeatmap,
    required this.gradeDistribution,
    required this.averageScores,
    required this.atRiskStudents,
    this.isFromCache = false,
  });
}

class StatisticsComparisonLoaded extends StatisticsState {
  final List<Map<String, dynamic>> comparisonData;
  StatisticsComparisonLoaded({required this.comparisonData});
}

class StatisticsError extends StatisticsState {
  final String message;
  StatisticsError(this.message);
}