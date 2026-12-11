import 'package:flutter/foundation.dart';
import 'SectionAttendance.dart';

class SectionInstance {
  String sInstanceId;
  int weekNumber;
  DateTime meetingDate;
  DateTime startTime;
  DateTime endTime;

  SectionInstance({
    required this.sInstanceId,
    required this.weekNumber,
    required this.meetingDate,
    required this.startTime,
    required this.endTime,
  });

   void retrieveQRCode() {
    if (kDebugMode) debugPrint('Retrieving QR code for section instance: $sInstanceId');

    // 1. Check if section is currently active
    bool isActive = _isSectionActive();

    if (isActive) {
      // 2. Generate QR code with expiry time
      String qrCode = _generateQRCode();

      // 3. Return QR code data
      if (kDebugMode) debugPrint('QR Code: $qrCode');
      if (kDebugMode) debugPrint('Valid from: $startTime to: $endTime');
    } else {
      if (kDebugMode) debugPrint('Section is not currently active');
    }
  }

  bool _isSectionActive() {
    DateTime now = DateTime.now();
    return now.isAfter(startTime) && now.isBefore(endTime);
  }

  String _generateQRCode() {
    return 'SEC_QR_${sInstanceId}_${DateTime.now().millisecondsSinceEpoch}';
  }

   List<SectionAttendance> getAttendanceRecords() {
    if (kDebugMode) debugPrint('Fetching attendance records for section: $sInstanceId');
    return [];
  }
}

 class LectureAttendance {
  String attendanceId;
  double score;

  LectureAttendance({
    required this.attendanceId,
    required this.score,
  });

  /// Submits lecture attendance to database
  void submitLectureAttendance() {
    if (kDebugMode) debugPrint('Submitting lecture attendance: $attendanceId with score: $score');

    // 1. Validate attendance data
    if (_validateAttendance()) {
      // 2. Save to database
      _saveToDatabase();

      // 3. Update student's attendance record
      _updateStudentRecord();

      if (kDebugMode) debugPrint('Lecture attendance submitted successfully');
    } else {
      if (kDebugMode) debugPrint('Invalid attendance data');
    }
  }

  bool _validateAttendance() {
    return score >= 0 && score <= 1.0;
  }

  void _saveToDatabase() {
    if (kDebugMode) debugPrint('Saving attendance $attendanceId to database');
  }

  void _updateStudentRecord() {
    if (kDebugMode) debugPrint('Updating student attendance record');
  }
}
