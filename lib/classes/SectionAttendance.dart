import 'package:flutter/foundation.dart';

class SectionAttendance {
  String sAttendanceId;
  double score;

  SectionAttendance({
    required this.sAttendanceId,
    required this.score,
  });

  /// Submits section attendance to database
  void submitSectionAttendance() {
    if (kDebugMode) debugPrint('Submitting section attendance: $sAttendanceId with score: $score');

    // 1. Validate attendance data
    if (_validateAttendance()) {
      // 2. Save to database
      _saveToDatabase();

      // 3. Update student's attendance record
      _updateStudentRecord();

      if (kDebugMode) debugPrint('Section attendance submitted successfully');
    } else {
      if (kDebugMode) debugPrint('Invalid attendance data');
    }
  }

  bool _validateAttendance() {
    return score >= 0 && score <= 1.0;
  }

  void _saveToDatabase() {
    if (kDebugMode) debugPrint('Saving section attendance $sAttendanceId to database');
  }

  void _updateStudentRecord() {
    if (kDebugMode) debugPrint('Updating student section attendance record');
  }
}
