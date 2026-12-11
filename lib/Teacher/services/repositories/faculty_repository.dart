import 'package:flutter/foundation.dart';
import '../datasources/supabase/faculty_datasource.dart';
import '../../models/course_offering.dart';

class FacultyRepository {
  final FacultyDataSource _dataSource;

  FacultyRepository(this._dataSource);

  Future<List<CourseOffering>> getTodayCourses(
      String facultyId,
      String role,
      ) async {
    if (kDebugMode) debugPrint('\n📦 ========================================');
    if (kDebugMode) debugPrint('📦 REPOSITORY: Getting Today\'s Courses');
    if (kDebugMode) debugPrint('📦 ========================================');

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayStr = today.toIso8601String().split('T')[0];

    if (kDebugMode) debugPrint('   Current Date: $todayStr');
    if (kDebugMode) debugPrint('   Day of Week: ${_getDayName(now.weekday)}');
    if (kDebugMode) debugPrint('   Faculty ID: $facultyId');
    if (kDebugMode) debugPrint('   Role: $role');
    if (kDebugMode) debugPrint('📦 ========================================\n');

    // Get courses from data source - already filtered by meetingdate
    final allCourses = await _dataSource.getFacultyCourses(facultyId, role);

    if (kDebugMode) debugPrint('\n📊 ========================================');
    if (kDebugMode) debugPrint('📊 COURSES FROM DATA SOURCE');
    if (kDebugMode) debugPrint('📊 ========================================');
    if (kDebugMode) debugPrint('   Total Courses Retrieved: ${allCourses.length}');

    if (allCourses.isEmpty) {
      if (kDebugMode) debugPrint('   ⚠️  No courses returned from database');
      if (kDebugMode) debugPrint('   This could mean:');
      if (kDebugMode) debugPrint('      - No instances scheduled for today ($todayStr)');
      if (kDebugMode) debugPrint('      - Faculty/TA not assigned to any courses');
      if (kDebugMode) debugPrint('      - Database connection issue');
    } else {
      if (kDebugMode) debugPrint('   📋 Course Details:');
      for (int i = 0; i < allCourses.length; i++) {
        final course = allCourses[i];
        if (kDebugMode) debugPrint('      ${i + 1}. ${course.courseCode} - ${course.courseTitle}');
        if (kDebugMode) debugPrint('         ID: ${course.id}');
        if (kDebugMode) debugPrint('         Offering ID: ${course.offeringId}');
        if (kDebugMode) debugPrint('         Schedule: ${course.schedule}');
      }
    }
    if (kDebugMode) debugPrint('📊 ========================================\n');

    if (kDebugMode) debugPrint('\n✅ ========================================');
    if (kDebugMode) debugPrint('✅ FINAL RESULT');
    if (kDebugMode) debugPrint('✅ ========================================');
    if (kDebugMode) debugPrint('   Courses to Return: ${allCourses.length}');
    if (kDebugMode) debugPrint('✅ ========================================\n');

    // Return all courses - no additional filtering needed
    // The database query already filters by meetingdate
    return allCourses;
  }

  String _getDayName(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'Monday';
      case DateTime.tuesday:
        return 'Tuesday';
      case DateTime.wednesday:
        return 'Wednesday';
      case DateTime.thursday:
        return 'Thursday';
      case DateTime.friday:
        return 'Friday';
      case DateTime.saturday:
        return 'Saturday';
      case DateTime.sunday:
        return 'Sunday';
      default:
        return 'Unknown';
    }
  }
}