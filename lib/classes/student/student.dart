import 'package:flutter/foundation.dart';
import '../enums.dart';

class Student {
  String studentId;
  String fullname;
  Major major;
  String email;
  AcademicLevel academicLevel;
  Semester currentSemester;

  Student({
    required this.studentId,
    required this.fullname,
    required this.major,
    required this.email,
    required this.academicLevel,
    required this.currentSemester,
  });

   void submitAttendance() {
    if (kDebugMode) debugPrint('Student $studentId ($fullname) submitting attendance...');

     String qrCodeData = _scanQRCode();

     if (_validateQRCode(qrCodeData)) {
       String attendanceId = _generateAttendanceId();
      double score = 1.0;

       _saveAttendance(attendanceId, score, qrCodeData);

      if (kDebugMode) debugPrint('Attendance submitted successfully for student $studentId');
    } else {
      if (kDebugMode) debugPrint('QR code expired or invalid!');
    }
  }

  String _scanQRCode() {
     return 'QR_${DateTime.now().millisecondsSinceEpoch}';
  }

  bool _validateQRCode(String qrCode) {
     return true;
  }

  String _generateAttendanceId() {
    return 'ATT_${studentId}_${DateTime.now().millisecondsSinceEpoch}';
  }

  void _saveAttendance(String attendanceId, double score, String qrData) {
     if (kDebugMode) debugPrint('Saving attendance: $attendanceId with score: $score');
  }
}

