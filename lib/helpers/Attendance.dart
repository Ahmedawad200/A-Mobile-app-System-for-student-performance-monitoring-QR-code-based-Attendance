// helpers/Attendance.dart

enum AttendanceType { lecture, section }

class Attendance {
  final String studentId;
  final String instanceId;
  final DateTime scanTime;
  final String status;
  final AttendanceType type;
  final String courseCode; // 👈 new
  final String courseName; // 👈 new

  Attendance({
    required this.studentId,
    required this.instanceId,
    required this.scanTime,
    required this.status,
    this.type = AttendanceType.lecture,
    this.courseCode = '',  // default so existing code doesn't break
    this.courseName = '',  // default so existing code doesn't break
  });
}