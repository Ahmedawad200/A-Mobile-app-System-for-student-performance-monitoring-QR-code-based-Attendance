import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StatisticsDataSource {
  final supabase = Supabase.instance.client;

  // ─────────────────────────────────────────────────────────────────────────────
  // SUMMARY STATS - Optimized with Future.wait for parallel execution
  // ─────────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getSummaryStats(
      String facultyId, String role,
      {String? semester, String? academicYear}) async {
    try {
      if (role == 'faculty') {
        var query = supabase
            .from('lecturecourseoffering')
            .select('lectureofferingid')
            .eq('facultysnn', facultyId);

        if (semester != null && academicYear != null) {
          query = query
              .eq('semester', semester)
              .eq('academicyear', academicYear);
        }

        final offerings = await query;
        final offeringIds = (offerings as List)
            .map((e) => e['lectureofferingid'] as String)
            .toList();

        if (offeringIds.isEmpty) {
          return {
            'totalStudents': 0,
            'totalSessions': 0,
            'attendanceRate': 0.0,
            'avgGradePoint': 0.0,
          };
        }

        // Run independent queries in parallel
        final results = await Future.wait([
          supabase
              .from('lectureenrollment')
              .select('studentid')
              .inFilter('lectureofferingid', offeringIds),
          supabase
              .from('lectureinstance')
              .select('linstanceid')
              .inFilter('lectureofferingid', offeringIds),
          supabase
              .from('evaluationsheet')
              .select('gradepoint')
              .inFilter('lectureofferingid', offeringIds)
              .not('gradepoint', 'is', null),
        ]);

        final enrollments = results[0] as List;
        final instances = results[1] as List;
        final grades = results[2] as List;

        final uniqueStudents =
            enrollments.map((e) => e['studentid'] as String).toSet().length;
        final instanceIds =
        instances.map((e) => e['linstanceid'] as String).toList();
        final totalSessions = instanceIds.length;

        double attendanceRate = 0.0;
        if (instanceIds.isNotEmpty && enrollments.isNotEmpty) {
          final enrolledCount = enrollments.length;
          final totalExpected = enrolledCount * totalSessions;

          final attendance = await supabase
              .from('lectureattendance')
              .select('studentid')
              .inFilter('linstanceid', instanceIds)
              .eq('ispresent', true);

          final presentCount = (attendance as List).length;
          if (totalExpected > 0) {
            attendanceRate = (presentCount / totalExpected) * 100;
          }
        }

        double avgGrade = 0.0;
        if (grades.isNotEmpty) {
          final sum = grades.fold<double>(
              0.0, (acc, e) => acc + (e['gradepoint'] as num).toDouble());
          avgGrade = sum / grades.length;
        }

        return {
          'totalStudents': uniqueStudents,
          'totalSessions': totalSessions,
          'attendanceRate': attendanceRate.clamp(0.0, 100.0),
          'avgGradePoint': avgGrade,
        };
      } else {
        // TA role
        final sectionTAs = await supabase
            .from('sectionta')
            .select('sectionofferingid')
            .eq('tasnn', facultyId);

        var sectionIds = (sectionTAs as List)
            .map((e) => e['sectionofferingid'] as String)
            .toList();

        if (sectionIds.isEmpty) {
          return {
            'totalStudents': 0,
            'totalSessions': 0,
            'attendanceRate': 0.0,
            'avgGradePoint': 0.0,
          };
        }

        if (semester != null && academicYear != null) {
          final filteredOfferings = await supabase
              .from('sectioncourseoffering')
              .select('sectionofferingid')
              .inFilter('sectionofferingid', sectionIds)
              .eq('semester', semester)
              .eq('academicyear', academicYear);
          sectionIds = (filteredOfferings as List)
              .map((e) => e['sectionofferingid'] as String)
              .toList();
          if (sectionIds.isEmpty) {
            return {
              'totalStudents': 0,
              'totalSessions': 0,
              'attendanceRate': 0.0,
              'avgGradePoint': 0.0,
            };
          }
        }

        final results = await Future.wait([
          supabase
              .from('sectionenrollment')
              .select('studentid')
              .inFilter('sectionofferingid', sectionIds),
          supabase
              .from('sectioninstance')
              .select('sinstanceid')
              .inFilter('sectionofferingid', sectionIds),
        ]);

        final enrollments = results[0] as List;
        final instances = results[1] as List;

        final uniqueStudents =
            enrollments.map((e) => e['studentid'] as String).toSet().length;
        final instanceIds =
        instances.map((e) => e['sinstanceid'] as String).toList();
        final totalSessions = instanceIds.length;

        double attendanceRate = 0.0;
        if (instanceIds.isNotEmpty && enrollments.isNotEmpty) {
          final enrolledCount = enrollments.length;
          final totalExpected = enrolledCount * totalSessions;

          final attendance = await supabase
              .from('sectionattendance')
              .select('studentid')
              .inFilter('sinstanceid', instanceIds)
              .eq('ispresent', true);

          final presentCount = (attendance as List).length;
          if (totalExpected > 0) {
            attendanceRate = (presentCount / totalExpected) * 100;
          }
        }

        return {
          'totalStudents': uniqueStudents,
          'totalSessions': totalSessions,
          'attendanceRate': attendanceRate.clamp(0.0, 100.0),
          'avgGradePoint': 0.0,
        };
      }
    } catch (e) {
      debugPrint('Error fetching summary stats: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> getPreviousSemesterStats(
      String facultyId,
      String role,
      String currentAcademicYear,
      String currentSemester) async {
    try {
      String? prevAcademicYear = currentAcademicYear;
      String? prevSemester;

      if (currentSemester == 'FALL') {
        prevSemester = 'SPRING';
        final prevYearInt = int.tryParse(currentAcademicYear) ?? 0;
        prevAcademicYear = (prevYearInt - 1).toString();
      } else if (currentSemester == 'SPRING') {
        prevSemester = 'FALL';
        prevAcademicYear = currentAcademicYear;
      } else {
        return null;
      }

      return await getSummaryStats(facultyId, role,
          semester: prevSemester, academicYear: prevAcademicYear);
    } catch (e) {
      debugPrint('Error fetching previous semester stats: $e');
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // COURSES
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getCourses(
      String facultyId, String role,
      {String? semester, String? academicYear}) async {
    try {
      if (role == 'faculty') {
        var query = supabase
            .from('lecturecourseoffering')
            .select('''
              lectureofferingid,
              coursecode,
              academicyear,
              semester,
              course:coursecode(coursename)
            ''')
            .eq('facultysnn', facultyId);

        if (semester != null && academicYear != null) {
          query = query
              .eq('semester', semester)
              .eq('academicyear', academicYear);
        }

        final response = await query;
        return (response as List).map((e) {
          return {
            'id': e['lectureofferingid'] as String,
            'courseCode': e['coursecode'] as String? ?? '',
            'courseTitle': (e['course'] as Map<String, dynamic>?)?['coursename'] as String? ?? '',
            'academicYear': e['academicyear'] as String? ?? '',
            'semester': e['semester'] as String? ?? '',
          };
        }).toList();
      } else {
        // TA role
        final sectionTAs = await supabase
            .from('sectionta')
            .select('sectionofferingid')
            .eq('tasnn', facultyId);

        final sectionIds = (sectionTAs as List)
            .map((e) => e['sectionofferingid'] as String)
            .toList();

        if (sectionIds.isEmpty) return [];

        var query = supabase
            .from('sectioncourseoffering')
            .select('''
              sectionofferingid,
              coursecode,
              groupnumber,
              academicyear,
              semester,
              course:coursecode(coursename)
            ''')
            .inFilter('sectionofferingid', sectionIds);

        if (semester != null && academicYear != null) {
          query = query
              .eq('semester', semester)
              .eq('academicyear', academicYear);
        }

        final response = await query;
        return (response as List).map((e) {
          return {
            'id': e['sectionofferingid'] as String,
            'courseCode': e['coursecode'] as String? ?? '',
            'courseTitle':
            '${(e['course'] as Map<String, dynamic>?)?['coursename'] as String? ?? ''} - Group ${e['groupnumber']}',
            'academicYear': e['academicyear'] as String? ?? '',
            'semester': e['semester'] as String? ?? '',
          };
        }).toList();
      }
    } catch (e) {
      debugPrint('Error fetching courses: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // WEEKLY ATTENDANCE
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getWeeklyAttendance(
      String offeringId, String role) async {
    try {
      if (role == 'faculty') {
        final instancesResponse = await supabase
            .from('lectureinstance')
            .select('linstanceid, weeknumber, meetingdate')
            .eq('lectureofferingid', offeringId)
            .order('weeknumber', ascending: true);

        final instances = instancesResponse as List;
        if (instances.isEmpty) return [];

        final enrolledResponse = await supabase
            .from('lectureenrollment')
            .select('studentid')
            .eq('lectureofferingid', offeringId);

        final enrolled = enrolledResponse as List;
        final enrolledCount = enrolled.length;
        if (enrolledCount == 0) return [];

        final allInstanceIds =
        instances.map((e) => e['linstanceid'] as String).toList();

        final allAttendanceResponse = await supabase
            .from('lectureattendance')
            .select('linstanceid')
            .inFilter('linstanceid', allInstanceIds)
            .eq('ispresent', true);

        final allAttendance = allAttendanceResponse as List;

        final presentPerInstance = <String, int>{};
        for (final att in allAttendance) {
          final iid = att['linstanceid'] as String;
          presentPerInstance[iid] = (presentPerInstance[iid] ?? 0) + 1;
        }

        final weekGroups = <int, List<String>>{};
        final weekDates = <int, DateTime?>{};
        for (final inst in instances) {
          final week = inst['weeknumber'] as int;
          weekGroups.putIfAbsent(week, () => []).add(inst['linstanceid'] as String);
          if (inst['meetingdate'] != null && !weekDates.containsKey(week)) {
            weekDates[week] = DateTime.tryParse(inst['meetingdate'].toString());
          }
        }

        final weeklyData = <Map<String, dynamic>>[];
        for (final entry in weekGroups.entries) {
          final instanceIds = entry.value;
          int presentCount = 0;
          for (final iid in instanceIds) {
            presentCount += presentPerInstance[iid] ?? 0;
          }
          final totalExpected = enrolledCount * instanceIds.length;
          final rate =
          totalExpected > 0 ? (presentCount / totalExpected) * 100 : 0.0;

          weeklyData.add({
            'week': entry.key,
            'presentCount': presentCount,
            'enrolledCount': enrolledCount,
            'rate': rate.clamp(0.0, 100.0),
            'date': weekDates[entry.key]?.toIso8601String(),
          });
        }

        weeklyData.sort(
                (a, b) => (a['week'] as int).compareTo(b['week'] as int));
        return weeklyData;
      } else {
        // TA role
        final instancesResponse = await supabase
            .from('sectioninstance')
            .select('sinstanceid, weeknumber, meetingdate')
            .eq('sectionofferingid', offeringId)
            .order('weeknumber', ascending: true);

        final instances = instancesResponse as List;
        if (instances.isEmpty) return [];

        final enrolledResponse = await supabase
            .from('sectionenrollment')
            .select('studentid')
            .eq('sectionofferingid', offeringId);

        final enrolled = enrolledResponse as List;
        final enrolledCount = enrolled.length;
        if (enrolledCount == 0) return [];

        final allInstanceIds =
        instances.map((e) => e['sinstanceid'] as String).toList();

        final allAttendanceResponse = await supabase
            .from('sectionattendance')
            .select('sinstanceid')
            .inFilter('sinstanceid', allInstanceIds)
            .eq('ispresent', true);

        final allAttendance = allAttendanceResponse as List;

        final presentPerInstance = <String, int>{};
        for (final att in allAttendance) {
          final iid = att['sinstanceid'] as String;
          presentPerInstance[iid] = (presentPerInstance[iid] ?? 0) + 1;
        }

        final weekGroups = <int, List<String>>{};
        final weekDates = <int, DateTime?>{};
        for (final inst in instances) {
          final week = inst['weeknumber'] as int;
          weekGroups.putIfAbsent(week, () => []).add(inst['sinstanceid'] as String);
          if (inst['meetingdate'] != null && !weekDates.containsKey(week)) {
            weekDates[week] = DateTime.tryParse(inst['meetingdate'].toString());
          }
        }

        final weeklyData = <Map<String, dynamic>>[];
        for (final entry in weekGroups.entries) {
          final instanceIds = entry.value;
          int presentCount = 0;
          for (final iid in instanceIds) {
            presentCount += presentPerInstance[iid] ?? 0;
          }
          final totalExpected = enrolledCount * instanceIds.length;
          final rate =
          totalExpected > 0 ? (presentCount / totalExpected) * 100 : 0.0;

          weeklyData.add({
            'week': entry.key,
            'presentCount': presentCount,
            'enrolledCount': enrolledCount,
            'rate': rate.clamp(0.0, 100.0),
            'date': weekDates[entry.key]?.toIso8601String(),
          });
        }

        weeklyData.sort(
                (a, b) => (a['week'] as int).compareTo(b['week'] as int));
        return weeklyData;
      }
    } catch (e) {
      debugPrint('Error fetching weekly attendance: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ATTENDANCE HEATMAP
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getAttendanceHeatmap(
      String offeringId, String role) async {
    try {
      if (role == 'faculty') {
        final instancesResponse = await supabase
            .from('lectureinstance')
            .select('linstanceid, weeknumber')
            .eq('lectureofferingid', offeringId)
            .order('weeknumber', ascending: true);

        final instances = instancesResponse as List;
        final instanceIds =
        instances.map((e) => e['linstanceid'] as String).toList();
        if (instanceIds.isEmpty) return [];

        final enrolledResponse = await supabase
            .from('lectureenrollment')
            .select('studentid, student:studentid(fullname)')
            .eq('lectureofferingid', offeringId);

        final enrolled = enrolledResponse as List;
        if (enrolled.isEmpty) return [];

        final allAttendanceResponse = await supabase
            .from('lectureattendance')
            .select('studentid, linstanceid, ispresent')
            .inFilter('linstanceid', instanceIds);

        final allAttendance = allAttendanceResponse as List;

        final presentMap = <String, Map<String, bool>>{};
        for (final att in allAttendance) {
          final sid = att['studentid'] as String;
          final iid = att['linstanceid'] as String;
          presentMap.putIfAbsent(sid, () => {})[iid] =
              att['ispresent'] == true;
        }

        return enrolled.map<Map<String, dynamic>>((e) {
          final sid = e['studentid'] as String;
          final studentPresenceMap = presentMap[sid] ?? {};
          final weeklyAttendance = instances
              .map<bool>((inst) =>
          studentPresenceMap[inst['linstanceid'] as String] ?? false)
              .toList();
          return {
            'studentId': sid,
            'studentName': (e['student'] as Map<String, dynamic>?)?['fullname']
            as String? ??
                sid,
            'attendance': weeklyAttendance,
          };
        }).toList();
      } else {
        // TA role
        final instancesResponse = await supabase
            .from('sectioninstance')
            .select('sinstanceid, weeknumber')
            .eq('sectionofferingid', offeringId)
            .order('weeknumber', ascending: true);

        final instances = instancesResponse as List;
        final instanceIds =
        instances.map((e) => e['sinstanceid'] as String).toList();
        if (instanceIds.isEmpty) return [];

        final enrolledResponse = await supabase
            .from('sectionenrollment')
            .select('studentid, student:studentid(fullname)')
            .eq('sectionofferingid', offeringId);

        final enrolled = enrolledResponse as List;
        if (enrolled.isEmpty) return [];

        final allAttendanceResponse = await supabase
            .from('sectionattendance')
            .select('studentid, sinstanceid, ispresent')
            .inFilter('sinstanceid', instanceIds);

        final allAttendance = allAttendanceResponse as List;

        final presentMap = <String, Map<String, bool>>{};
        for (final att in allAttendance) {
          final sid = att['studentid'] as String;
          final iid = att['sinstanceid'] as String;
          presentMap.putIfAbsent(sid, () => {})[iid] =
              att['ispresent'] == true;
        }

        return enrolled.map<Map<String, dynamic>>((e) {
          final sid = e['studentid'] as String;
          final studentPresenceMap = presentMap[sid] ?? {};
          final weeklyAttendance = instances
              .map<bool>((inst) =>
          studentPresenceMap[inst['sinstanceid'] as String] ?? false)
              .toList();
          return {
            'studentId': sid,
            'studentName': (e['student'] as Map<String, dynamic>?)?['fullname']
            as String? ??
                sid,
            'attendance': weeklyAttendance,
          };
        }).toList();
      }
    } catch (e) {
      debugPrint('Error fetching attendance heatmap: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // GRADE DISTRIBUTION
  // ─────────────────────────────────────────────────────────────────────────────

  Future<Map<String, int>> getGradeDistribution(String offeringId) async {
    try {
      final gradesResponse = await supabase
          .from('evaluationsheet')
          .select('lettergrade')
          .eq('lectureofferingid', offeringId)
          .not('lettergrade', 'is', null);

      final grades = gradesResponse as List;
      final distribution = <String, int>{
        'A': 0,
        'A-': 0,
        'B+': 0,
        'B': 0,
        'B-': 0,
        'C+': 0,
        'C': 0,
        'C-': 0,
        'D': 0,
        'F': 0,
      };

      for (final g in grades) {
        final letter = g['lettergrade'] as String? ?? '';
        if (distribution.containsKey(letter)) {
          distribution[letter] = distribution[letter]! + 1;
        }
      }

      return distribution;
    } catch (e) {
      debugPrint('Error fetching grade distribution: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // AVERAGE SCORES
  // ─────────────────────────────────────────────────────────────────────────────

  Future<Map<String, double>> getAverageScores(String offeringId) async {
    try {
      final scoresResponse = await supabase
          .from('evaluationsheet')
          .select(
          'midterm, assignments, quizzes, labscore, finalexam, lecture_attendance, section_attendance')
          .eq('lectureofferingid', offeringId);

      final scores = scoresResponse as List;
      if (scores.isEmpty) {
        return {
          'midterm': 0.0,
          'assignments': 0.0,
          'quizzes': 0.0,
          'lab': 0.0,
          'final': 0.0,
          'lecture_attendance': 0.0,
          'section_attendance': 0.0,
        };
      }

      double sumMid = 0,
          sumAssign = 0,
          sumQuiz = 0,
          sumLab = 0,
          sumFinal = 0,
          sumLectureAtt = 0,
          sumSectionAtt = 0;
      int countMid = 0,
          countAssign = 0,
          countQuiz = 0,
          countLab = 0,
          countFinal = 0,
          countLectureAtt = 0,
          countSectionAtt = 0;

      for (final s in scores) {
        if (s['midterm'] != null) {
          sumMid += (s['midterm'] as num).toDouble();
          countMid++;
        }
        if (s['assignments'] != null) {
          sumAssign += (s['assignments'] as num).toDouble();
          countAssign++;
        }
        if (s['quizzes'] != null) {
          sumQuiz += (s['quizzes'] as num).toDouble();
          countQuiz++;
        }
        if (s['labscore'] != null) {
          sumLab += (s['labscore'] as num).toDouble();
          countLab++;
        }
        if (s['finalexam'] != null) {
          sumFinal += (s['finalexam'] as num).toDouble();
          countFinal++;
        }
        if (s['lecture_attendance'] != null) {
          sumLectureAtt += (s['lecture_attendance'] as num).toDouble();
          countLectureAtt++;
        }
        if (s['section_attendance'] != null) {
          sumSectionAtt += (s['section_attendance'] as num).toDouble();
          countSectionAtt++;
        }
      }

      return {
        'midterm': countMid > 0 ? sumMid / countMid : 0.0,
        'assignments': countAssign > 0 ? sumAssign / countAssign : 0.0,
        'quizzes': countQuiz > 0 ? sumQuiz / countQuiz : 0.0,
        'lab': countLab > 0 ? sumLab / countLab : 0.0,
        'final': countFinal > 0 ? sumFinal / countFinal : 0.0,
        'lecture_attendance':
        countLectureAtt > 0 ? sumLectureAtt / countLectureAtt : 0.0,
        'section_attendance':
        countSectionAtt > 0 ? sumSectionAtt / countSectionAtt : 0.0,
      };
    } catch (e) {
      debugPrint('Error fetching average scores: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // AT-RISK STUDENTS
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getAtRiskStudents(
      String offeringId, String role) async {
    try {
      if (role == 'faculty') {
        final results = await Future.wait([
          supabase
              .from('lectureenrollment')
              .select('studentid, student:studentid(fullname, email)')
              .eq('lectureofferingid', offeringId),
          supabase
              .from('lectureinstance')
              .select('linstanceid')
              .eq('lectureofferingid', offeringId),
          supabase
              .from('evaluationsheet')
              .select(
              'studentid, totalgrade, gradepoint, lettergrade, midterm, assignments, quizzes, finalexam, labscore')
              .eq('lectureofferingid', offeringId),
        ]);

        final enrolled = results[0] as List;
        final instances = results[1] as List;
        final grades = results[2] as List;

        if (enrolled.isEmpty) return [];

        final instanceIds =
        instances.map((e) => e['linstanceid'] as String).toList();
        final totalSessions = instanceIds.length;

        final allAttendance = instanceIds.isNotEmpty
            ? await supabase
            .from('lectureattendance')
            .select('studentid')
            .inFilter('linstanceid', instanceIds)
            .eq('ispresent', true)
            : <dynamic>[];

        final presentCounts = <String, int>{};
        for (final att in allAttendance) {
          final sid = att['studentid'] as String;
          presentCounts[sid] = (presentCounts[sid] ?? 0) + 1;
        }

        final gradeMap = <String, Map<String, dynamic>>{};
        for (final g in grades) {
          gradeMap[g['studentid'] as String] = g as Map<String, dynamic>;
        }

        final atRisk = <Map<String, dynamic>>[];
        for (final enr in enrolled) {
          final studentId = enr['studentid'] as String;
          final studentData = enr['student'] as Map<String, dynamic>?;
          final studentName = studentData?['fullname'] as String? ?? studentId;
          final studentEmail = studentData?['email'] as String?;

          final presentCount = presentCounts[studentId] ?? 0;
          final attendanceRate =
          totalSessions > 0 ? (presentCount / totalSessions) * 100 : 0.0;

          final grade = gradeMap[studentId];
          final totalGrade =
          grade != null ? (grade['totalgrade'] as num?)?.toDouble() : null;
          final letterGrade = grade?['lettergrade'] as String?;

          double? predictedGrade;
          if (grade != null &&
              (grade['finalexam'] == null ||
                  (grade['finalexam'] as num) == 0)) {
            final midterm = (grade['midterm'] as num?)?.toDouble() ?? 0;
            final assignments =
                (grade['assignments'] as num?)?.toDouble() ?? 0;
            final quizzes = (grade['quizzes'] as num?)?.toDouble() ?? 0;
            final lab = (grade['labscore'] as num?)?.toDouble() ?? 0;

            final hasLab = lab > 0;
            const midtermMax = 20.0;
            const assignmentsMax = 10.0;
            const quizzesMax = 10.0;
            final labMax = hasLab ? 10.0 : 0.0;
            final finalMax = hasLab ? 50.0 : 60.0;

            final currentTotal = midterm + assignments + quizzes + lab;
            final currentMax =
                midtermMax + assignmentsMax + quizzesMax + labMax;
            final currentPct =
            currentMax > 0 ? (currentTotal / currentMax) : 0.5;
            predictedGrade = currentPct * finalMax;
          }

          final isLowAttendance = attendanceRate < 70;
          final isLowGrade = totalGrade != null && totalGrade < 50;

          if (isLowAttendance || isLowGrade) {
            atRisk.add({
              'studentId': studentId,
              'studentName': studentName,
              'email': studentEmail,
              'attendanceRate': attendanceRate,
              'totalGrade': totalGrade,
              'letterGrade': letterGrade,
              'predictedGrade': predictedGrade,
              'isLowAttendance': isLowAttendance,
              'isLowGrade': isLowGrade,
            });
          }
        }

        atRisk.sort((a, b) => (a['attendanceRate'] as double)
            .compareTo(b['attendanceRate'] as double));
        return atRisk;
      } else {
        // TA role
        final results = await Future.wait([
          supabase
              .from('sectionenrollment')
              .select('studentid, student:studentid(fullname, email)')
              .eq('sectionofferingid', offeringId),
          supabase
              .from('sectioninstance')
              .select('sinstanceid')
              .eq('sectionofferingid', offeringId),
        ]);

        final enrolled = results[0] as List;
        final instances = results[1] as List;

        if (enrolled.isEmpty) return [];

        final instanceIds =
        instances.map((e) => e['sinstanceid'] as String).toList();
        final totalSessions = instanceIds.length;

        final allAttendance = instanceIds.isNotEmpty
            ? await supabase
            .from('sectionattendance')
            .select('studentid')
            .inFilter('sinstanceid', instanceIds)
            .eq('ispresent', true)
            : <dynamic>[];

        final presentCounts = <String, int>{};
        for (final att in allAttendance) {
          final sid = att['studentid'] as String;
          presentCounts[sid] = (presentCounts[sid] ?? 0) + 1;
        }

        final atRisk = <Map<String, dynamic>>[];
        for (final enr in enrolled) {
          final studentId = enr['studentid'] as String;
          final studentData = enr['student'] as Map<String, dynamic>?;
          final studentName = studentData?['fullname'] as String? ?? studentId;
          final studentEmail = studentData?['email'] as String?;

          final presentCount = presentCounts[studentId] ?? 0;
          final attendanceRate =
          totalSessions > 0 ? (presentCount / totalSessions) * 100 : 0.0;

          if (attendanceRate < 70) {
            atRisk.add({
              'studentId': studentId,
              'studentName': studentName,
              'email': studentEmail,
              'attendanceRate': attendanceRate,
              'totalGrade': null,
              'letterGrade': null,
              'predictedGrade': null,
              'isLowAttendance': true,
              'isLowGrade': false,
            });
          }
        }

        atRisk.sort((a, b) => (a['attendanceRate'] as double)
            .compareTo(b['attendanceRate'] as double));
        return atRisk;
      }
    } catch (e) {
      debugPrint('Error fetching at-risk students: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STUDENT DETAILS
  // ─────────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getStudentDetails(
      String offeringId, String role, String studentId) async {
    try {
      final result = <String, dynamic>{};

      if (role == 'faculty') {
        final instancesResponse = await supabase
            .from('lectureinstance')
            .select('linstanceid, weeknumber')
            .eq('lectureofferingid', offeringId)
            .order('weeknumber', ascending: true);

        final instances = instancesResponse as List;
        final allInstanceIds =
        instances.map((e) => e['linstanceid'] as String).toList();

        final attendanceResponse = allInstanceIds.isNotEmpty
            ? await supabase
            .from('lectureattendance')
            .select('linstanceid, ispresent')
            .eq('studentid', studentId)
            .inFilter('linstanceid', allInstanceIds)
            : <dynamic>[];

        final attendance = attendanceResponse;

        final presentMap = <String, bool>{};
        for (final att in attendance) {
          presentMap[att['linstanceid'] as String] = att['ispresent'] == true;
        }

        final weeklyAttendance = instances.map<Map<String, dynamic>>((inst) {
          final iid = inst['linstanceid'] as String;
          return {
            'week': inst['weeknumber'] as int,
            'rate': (presentMap[iid] ?? false) ? 100.0 : 0.0,
          };
        }).toList();

        result['weeklyAttendance'] = weeklyAttendance;

        if (weeklyAttendance.length >= 3) {
          final recent = weeklyAttendance
              .sublist(weeklyAttendance.length - 3)
              .map((e) => e['rate'] as double)
              .toList();
          if (recent[0] > recent[1] && recent[1] > recent[2]) {
            result['trend'] = 'declining';
          } else if (recent[0] < recent[1] && recent[1] < recent[2]) {
            result['trend'] = 'improving';
          } else {
            result['trend'] = 'stable';
          }
        } else {
          result['trend'] = 'stable';
        }

        final scores = await supabase
            .from('evaluationsheet')
            .select(
            'midterm, assignments, quizzes, labscore, finalexam, lecture_attendance, section_attendance')
            .eq('lectureofferingid', offeringId)
            .eq('studentid', studentId)
            .maybeSingle();

        if (scores != null) {
          result['scores'] = {
            'midterm': (scores['midterm'] as num?)?.toDouble() ?? 0.0,
            'assignments': (scores['assignments'] as num?)?.toDouble() ?? 0.0,
            'quizzes': (scores['quizzes'] as num?)?.toDouble() ?? 0.0,
            'lab': (scores['labscore'] as num?)?.toDouble() ?? 0.0,
            'final': (scores['finalexam'] as num?)?.toDouble() ?? 0.0,
            'lecture_attendance':
            (scores['lecture_attendance'] as num?)?.toDouble() ?? 0.0,
            'section_attendance':
            (scores['section_attendance'] as num?)?.toDouble() ?? 0.0,
          };

          final weakComponents = <String>[];
          if (((scores['midterm'] as num?)?.toDouble() ?? 0) < 10) {
            weakComponents.add('Midterm');
          }
          if (((scores['assignments'] as num?)?.toDouble() ?? 0) < 5) {
            weakComponents.add('Assignments');
          }
          if (((scores['quizzes'] as num?)?.toDouble() ?? 0) < 5) {
            weakComponents.add('Quizzes');
          }
          if (((scores['finalexam'] as num?)?.toDouble() ?? 0) < 30) {
            weakComponents.add('Final Exam');
          }
          result['weakComponents'] = weakComponents;
        }
      } else {
        // TA role
        final instancesResponse = await supabase
            .from('sectioninstance')
            .select('sinstanceid, weeknumber')
            .eq('sectionofferingid', offeringId)
            .order('weeknumber', ascending: true);

        final instances = instancesResponse as List;
        final allInstanceIds =
        instances.map((e) => e['sinstanceid'] as String).toList();

        final attendanceResponse = allInstanceIds.isNotEmpty
            ? await supabase
            .from('sectionattendance')
            .select('sinstanceid, ispresent')
            .eq('studentid', studentId)
            .inFilter('sinstanceid', allInstanceIds)
            : <dynamic>[];

        final attendance = attendanceResponse;

        final presentMap = <String, bool>{};
        for (final att in attendance) {
          presentMap[att['sinstanceid'] as String] = att['ispresent'] == true;
        }

        final weeklyAttendance = instances.map<Map<String, dynamic>>((inst) {
          final iid = inst['sinstanceid'] as String;
          return {
            'week': inst['weeknumber'] as int,
            'rate': (presentMap[iid] ?? false) ? 100.0 : 0.0,
          };
        }).toList();

        result['weeklyAttendance'] = weeklyAttendance;

        if (weeklyAttendance.length >= 3) {
          final recent = weeklyAttendance
              .sublist(weeklyAttendance.length - 3)
              .map((e) => e['rate'] as double)
              .toList();
          if (recent[0] > recent[1] && recent[1] > recent[2]) {
            result['trend'] = 'declining';
          } else if (recent[0] < recent[1] && recent[1] < recent[2]) {
            result['trend'] = 'improving';
          } else {
            result['trend'] = 'stable';
          }
        } else {
          result['trend'] = 'stable';
        }
      }

      return result;
    } catch (e) {
      debugPrint('Error fetching student details: $e');
      return {};
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // ABSENT STUDENTS FOR WEEK
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getAbsentStudentsForWeek(
      String offeringId, String role, int weekNumber) async {
    try {
      if (role == 'faculty') {
        final instancesResponse = await supabase
            .from('lectureinstance')
            .select('linstanceid')
            .eq('lectureofferingid', offeringId)
            .eq('weeknumber', weekNumber);

        final instances = instancesResponse as List;
        final instanceIds =
        instances.map((e) => e['linstanceid'] as String).toList();
        if (instanceIds.isEmpty) return [];

        final enrolledResponse = await supabase
            .from('lectureenrollment')
            .select('studentid, student:studentid(fullname, email)')
            .eq('lectureofferingid', offeringId);

        final enrolled = enrolledResponse as List;
        if (enrolled.isEmpty) return [];

        final presentAttendanceResponse = await supabase
            .from('lectureattendance')
            .select('studentid')
            .inFilter('linstanceid', instanceIds)
            .eq('ispresent', true);

        final presentAttendance = presentAttendanceResponse as List;

        final presentStudentIds =
        presentAttendance.map((e) => e['studentid'] as String).toSet();

        return enrolled
            .where((enr) =>
        !presentStudentIds.contains(enr['studentid'] as String))
            .map<Map<String, dynamic>>((enr) {
          final studentData = enr['student'] as Map<String, dynamic>?;
          return {
            'studentId': enr['studentid'] as String,
            'studentName':
            studentData?['fullname'] as String? ?? enr['studentid'] as String,
            'email': studentData?['email'] as String?,
          };
        }).toList();
      } else {
        // TA role
        final instancesResponse = await supabase
            .from('sectioninstance')
            .select('sinstanceid')
            .eq('sectionofferingid', offeringId)
            .eq('weeknumber', weekNumber);

        final instances = instancesResponse as List;
        final instanceIds =
        instances.map((e) => e['sinstanceid'] as String).toList();
        if (instanceIds.isEmpty) return [];

        final enrolledResponse = await supabase
            .from('sectionenrollment')
            .select('studentid, student:studentid(fullname, email)')
            .eq('sectionofferingid', offeringId);

        final enrolled = enrolledResponse as List;
        if (enrolled.isEmpty) return [];

        final presentAttendanceResponse = await supabase
            .from('sectionattendance')
            .select('studentid')
            .inFilter('sinstanceid', instanceIds)
            .eq('ispresent', true);

        final presentAttendance = presentAttendanceResponse as List;

        final presentStudentIds =
        presentAttendance.map((e) => e['studentid'] as String).toSet();

        return enrolled
            .where((enr) =>
        !presentStudentIds.contains(enr['studentid'] as String))
            .map<Map<String, dynamic>>((enr) {
          final studentData = enr['student'] as Map<String, dynamic>?;
          return {
            'studentId': enr['studentid'] as String,
            'studentName':
            studentData?['fullname'] as String? ?? enr['studentid'] as String,
            'email': studentData?['email'] as String?,
          };
        }).toList();
      }
    } catch (e) {
      debugPrint('Error fetching absent students: $e');
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // COMPARISON
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getComparisonWeeklyAttendance(
      List<String> offeringIds, String role) async {
    final results = <Map<String, dynamic>>[];
    for (final offeringId in offeringIds) {
      try {
        final weekly = await getWeeklyAttendance(offeringId, role);
        results.add({
          'offeringId': offeringId,
          'weeklyAttendance': weekly,
        });
      } catch (e) {
        debugPrint('Error fetching comparison data for $offeringId: $e');
        results.add({
          'offeringId': offeringId,
          'weeklyAttendance': <Map<String, dynamic>>[],
        });
      }
    }
    return results;
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // AVAILABLE SEMESTERS
  // ─────────────────────────────────────────────────────────────────────────────

  Future<List<String>> getAvailableSemesters(
      String facultyId, String role) async {
    try {
      final semesters = <Map<String, String>>[];
      final seen = <String>{};

      if (role == 'faculty') {
        final response = await supabase
            .from('lecturecourseoffering')
            .select('academicyear, semester')
            .eq('facultysnn', facultyId);

        for (final item in (response as List)) {
          final key = '${item['academicyear']}-${item['semester']}';
          if (!seen.contains(key)) {
            seen.add(key);
            semesters.add({
              'academicYear': item['academicyear'] as String? ?? '',
              'semester': item['semester'] as String? ?? '',
            });
          }
        }
      } else {
        // TA role
        final sectionTAs = await supabase
            .from('sectionta')
            .select('sectionofferingid')
            .eq('tasnn', facultyId);

        final sectionIds = (sectionTAs as List)
            .map((e) => e['sectionofferingid'] as String)
            .toList();
        if (sectionIds.isEmpty) return [];

        final response = await supabase
            .from('sectioncourseoffering')
            .select('academicyear, semester')
            .inFilter('sectionofferingid', sectionIds);

        for (final item in (response as List)) {
          final key = '${item['academicyear']}-${item['semester']}';
          if (!seen.contains(key)) {
            seen.add(key);
            semesters.add({
              'academicYear': item['academicyear'] as String? ?? '',
              'semester': item['semester'] as String? ?? '',
            });
          }
        }
      }

      semesters.sort((a, b) {
        final yearCmp =
        (b['academicYear'] ?? '').compareTo(a['academicYear'] ?? '');
        if (yearCmp != 0) return yearCmp;
        const semOrder = {'FALL': 2, 'SPRING': 1};
        return (semOrder[b['semester']] ?? 0)
            .compareTo(semOrder[a['semester']] ?? 0);
      });

      return semesters
          .map((s) => '${s['academicYear']} - ${s['semester']}')
          .toList();
    } catch (e) {
      debugPrint('Error fetching available semesters: $e');
      return [];
    }
  }
}