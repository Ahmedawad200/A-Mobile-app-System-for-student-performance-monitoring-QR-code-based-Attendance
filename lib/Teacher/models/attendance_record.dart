/// Model for Attendance Record with full details
class AttendanceRecord {
  final String attendanceId;
  final String studentId;
  final String? studentName;
  final String? studentCode;
  final String instanceId;
  final DateTime scanTime;
  final String status;
  final String? courseTitle;
  final String? courseCode;
  final int? weekNumber;

  AttendanceRecord({
    required this.attendanceId,
    required this.studentId,
    this.studentName,
    this.studentCode,
    required this.instanceId,
    required this.scanTime,
    required this.status,
    this.courseTitle,
    this.courseCode,
    this.weekNumber,
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceRecord(
      attendanceId: json['AttendanceId']?.toString() ?? '',
      studentId: json['StudentId']?.toString() ?? '',
      studentName: json['Student']?['User']?['FullName'] as String?,
      studentCode: json['Student']?['StudentCode'] as String?,
      instanceId: json['InstanceId']?.toString() ?? '',
      scanTime: json['ScanTime'] != null 
          ? DateTime.parse(json['ScanTime'].toString())
          : DateTime.now(),
      status: json['Status']?.toString() ?? 'Present',
      courseTitle: json['LectureInstance']?['LectureOffering']?['Course']?['Title'] as String?,
      courseCode: json['LectureInstance']?['LectureOffering']?['Course']?['Code'] as String?,
      weekNumber: json['LectureInstance']?['WeekNumber'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'AttendanceId': attendanceId,
      'StudentId': studentId,
      'StudentName': studentName,
      'StudentCode': studentCode,
      'InstanceId': instanceId,
      'ScanTime': scanTime.toIso8601String(),
      'Status': status,
      'CourseTitle': courseTitle,
      'CourseCode': courseCode,
      'WeekNumber': weekNumber,
    };
  }

  /// From cached map (same shape as toJson).
  factory AttendanceRecord.fromCache(Map<String, dynamic> map) {
    return AttendanceRecord(
      attendanceId: map['AttendanceId']?.toString() ?? '',
      studentId: map['StudentId']?.toString() ?? '',
      studentName: map['StudentName'] as String?,
      studentCode: map['StudentCode'] as String?,
      instanceId: map['InstanceId']?.toString() ?? '',
      scanTime: map['ScanTime'] != null
          ? DateTime.parse(map['ScanTime'].toString())
          : DateTime.now(),
      status: map['Status']?.toString() ?? 'Present',
      courseTitle: map['CourseTitle'] as String?,
      courseCode: map['CourseCode'] as String?,
      weekNumber: map['WeekNumber'] as int?,
    );
  }
}

