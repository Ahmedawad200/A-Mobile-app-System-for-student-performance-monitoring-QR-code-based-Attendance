import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qra/ustils/supabase_manager.dart';

/// Service for fetching teacher/faculty statistics
class StatisticsService {
  final supabase = SupabaseManager.client;

  // Helper method to parse time string
  TimeOfDay? _parseTimeString(dynamic timeValue) {
    if (timeValue == null) return null;

    try {
      String timeStr = timeValue.toString();
      if (timeStr.contains('.')) {
        timeStr = timeStr.split('.').first;
      }

      final parts = timeStr.split(':');
      if (parts.length >= 2) {
        return TimeOfDay(
          hour: int.parse(parts[0]),
          minute: int.parse(parts[1]),
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error parsing time: $e');
    }
    return null;
  }

  // Helper method to check if current time is between start and end
  bool _isCurrentTimeBetween(
      TimeOfDay current, TimeOfDay start, TimeOfDay end) {
    final currentMinutes = current.hour * 60 + current.minute;
    final startMinutes = start.hour * 60 + start.minute;
    final endMinutes = end.hour * 60 + end.minute;

    return currentMinutes >= startMinutes && currentMinutes <= endMinutes;
  }

  /// Get currently LIVE sessions (happening right now based on local time)
  Future<int> getLiveSessionsCount(String userSnn, String role) async {
    try {
      // Use local time so schedule comparison is correct for Cairo (or any timezone)
      final now = DateTime.now();
      final todayStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final currentTime = TimeOfDay.fromDateTime(now);

      if (role == 'teacher_assistant') {
        final sectionTAs = await supabase
            .from('sectionta')
            .select('sectionofferingid')
            .eq('tasnn', userSnn);

        if ((sectionTAs as List).isEmpty) return 0;

        final sectionIds =
        sectionTAs.map((e) => e['sectionofferingid']).toList();

        final instances = await supabase
            .from('sectioninstance')
            .select('starttime, endtime')
            .inFilter('sectionofferingid', sectionIds)
            .eq('meetingdate', todayStr);

        int liveCount = 0;
        for (var instance in instances as List) {
          final startTime = _parseTimeString(instance['starttime']);
          final endTime = _parseTimeString(instance['endtime']);

          if (startTime != null && endTime != null) {
            if (_isCurrentTimeBetween(currentTime, startTime, endTime)) {
              liveCount++;
            }
          }
        }
        return liveCount;
      } else {
        final lectureOfferings = await supabase
            .from('lecturecourseoffering')
            .select('lectureofferingid')
            .eq('facultysnn', userSnn);

        if ((lectureOfferings as List).isEmpty) return 0;

        final lectureIds =
        lectureOfferings.map((e) => e['lectureofferingid']).toList();

        final instances = await supabase
            .from('lectureinstance')
            .select('starttime, endtime')
            .inFilter('lectureofferingid', lectureIds)
            .eq('meetingdate', todayStr);

        int liveCount = 0;
        for (var instance in instances as List) {
          final startTime = _parseTimeString(instance['starttime']);
          final endTime = _parseTimeString(instance['endtime']);

          if (startTime != null && endTime != null) {
            if (_isCurrentTimeBetween(currentTime, startTime, endTime)) {
              liveCount++;
            }
          }
        }
        return liveCount;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error fetching live sessions: $e');
      return 0;
    }
  }

  /// Get total students count across all faculty's courses (unique students)
  Future<int> getTotalStudents(String userSnn, String role) async {
    try {
      if (role == 'teacher_assistant') {
        final sectionTAs = await supabase
            .from('sectionta')
            .select('sectionofferingid')
            .eq('tasnn', userSnn);

        if ((sectionTAs as List).isEmpty) return 0;

        final sectionIds =
        sectionTAs.map((e) => e['sectionofferingid']).toList();

        final enrollments = await supabase
            .from('sectionenrollment')
            .select('studentid')
            .inFilter('sectionofferingid', sectionIds);

        final uniqueStudents = <String>{};
        for (var item in enrollments as List) {
          uniqueStudents.add(item['studentid'].toString());
        }

        return uniqueStudents.length;
      } else {
        final lectureOfferings = await supabase
            .from('lecturecourseoffering')
            .select('lectureofferingid')
            .eq('facultysnn', userSnn);

        if ((lectureOfferings as List).isEmpty) return 0;

        final lectureIds =
        lectureOfferings.map((e) => e['lectureofferingid']).toList();

        final enrollments = await supabase
            .from('lectureenrollment')
            .select('studentid')
            .inFilter('lectureofferingid', lectureIds);

        final uniqueStudents = <String>{};
        for (var item in enrollments as List) {
          uniqueStudents.add(item['studentid'].toString());
        }

        return uniqueStudents.length;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error fetching student count: $e');
      return 0;
    }
  }

  /// Get today's lectures/sections count (all scheduled for today, not just live)
  Future<int> getActiveTodayLectures(String userSnn, String role) async {
    try {
      final now = DateTime.now();
      final todayStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      if (role == 'teacher_assistant') {
        final sectionTAs = await supabase
            .from('sectionta')
            .select('sectionofferingid')
            .eq('tasnn', userSnn);

        if ((sectionTAs as List).isEmpty) return 0;

        final sectionIds =
        sectionTAs.map((e) => e['sectionofferingid']).toList();

        final response = await supabase
            .from('sectioninstance')
            .select('sinstanceid')
            .inFilter('sectionofferingid', sectionIds)
            .eq('meetingdate', todayStr);

        return (response as List).length;
      } else {
        final lectureOfferings = await supabase
            .from('lecturecourseoffering')
            .select('lectureofferingid')
            .eq('facultysnn', userSnn);

        if ((lectureOfferings as List).isEmpty) return 0;

        final lectureIds =
        lectureOfferings.map((e) => e['lectureofferingid']).toList();

        final response = await supabase
            .from('lectureinstance')
            .select('linstanceid')
            .inFilter('lectureofferingid', lectureIds)
            .eq('meetingdate', todayStr);

        return (response as List).length;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error fetching active today lectures: $e');
      return 0;
    }
  }

  /// Get upcoming sessions (future sessions not including today)
  Future<int> getUpcomingSessions(String userSnn, String role) async {
    try {
      final now = DateTime.now();
      final todayStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      if (role == 'teacher_assistant') {
        final sectionTAs = await supabase
            .from('sectionta')
            .select('sectionofferingid')
            .eq('tasnn', userSnn);

        if ((sectionTAs as List).isEmpty) return 0;

        final sectionIds =
        sectionTAs.map((e) => e['sectionofferingid']).toList();

        final response = await supabase
            .from('sectioninstance')
            .select('sinstanceid')
            .inFilter('sectionofferingid', sectionIds)
            .gt('meetingdate', todayStr);

        return (response as List).length;
      } else {
        final lectureOfferings = await supabase
            .from('lecturecourseoffering')
            .select('lectureofferingid')
            .eq('facultysnn', userSnn);

        if ((lectureOfferings as List).isEmpty) return 0;

        final lectureIds =
        lectureOfferings.map((e) => e['lectureofferingid']).toList();

        final response = await supabase
            .from('lectureinstance')
            .select('linstanceid')
            .inFilter('lectureofferingid', lectureIds)
            .gt('meetingdate', todayStr);

        return (response as List).length;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error fetching upcoming sessions: $e');
      return 0;
    }
  }

  /// Get all statistics at once
  Future<Map<String, int>> getAllStatistics(
      String userSnn, String role) async {
    final results = await Future.wait([
      getActiveTodayLectures(userSnn, role),
      getLiveSessionsCount(userSnn, role),
      getTotalStudents(userSnn, role),
    ]);

    return {
      'todayLectures': results[0],
      'activeSessions': results[1], // Currently live sessions (local time)
      'totalStudents': results[2],
    };
  }
}