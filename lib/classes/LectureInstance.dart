import 'package:flutter/foundation.dart';
import '../Teacher/models/lecture_attendance.dart';

class LectureInstance {
  String lInstanceId;
  int weekNumber;
  DateTime meetingDate;
  DateTime startTime;
  DateTime endTime;

  LectureInstance({
    required this.lInstanceId,
    required this.weekNumber,
    required this.meetingDate,
    required this.startTime,
    required this.endTime,
  });

   void retrieveQRCode() {
    if (kDebugMode) debugPrint('Retrieving QR code for lecture instance: $lInstanceId');

    // 1. Check if lecture is currently active
    bool isActive = _isLectureActive();

    if (isActive) {
      // 2. Generate QR code with expiry time
      String qrCode = _generateQRCode();

      // 3. Return QR code data
      if (kDebugMode) debugPrint('QR Code: $qrCode');
      if (kDebugMode) debugPrint('Valid from: $startTime to: $endTime');
    } else {
      if (kDebugMode) debugPrint('Lecture is not currently active');
    }
  }

  bool _isLectureActive() {
    DateTime now = DateTime.now();
    return now.isAfter(startTime) && now.isBefore(endTime);
  }

  String _generateQRCode() {
    return 'LEC_QR_${lInstanceId}_${DateTime.now().millisecondsSinceEpoch}';
  }

   List<LectureAttendance> getAttendanceRecords() {
    if (kDebugMode) debugPrint('Fetching attendance records for lecture: $lInstanceId');
    return [];
  }
}