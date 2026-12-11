// helpers/attendance_model.dart  — full replacement
// Changes:
//  • Carries courseCode + courseName
//  • fromJsonWithType accepts optional course fields
//  • toJson serialises the new fields

import 'Attendance.dart';

class AttendanceModel extends Attendance {
  AttendanceModel({
    required super.studentId,
    required super.instanceId,
    required super.scanTime,
    required super.status,
    super.type,
    super.courseCode,
    super.courseName,
  });

  /// Original factory — kept for backwards compatibility.
  factory AttendanceModel.fromJson(Map<String, dynamic> json) {
    final isLecture = json.containsKey('linstanceid');
    return AttendanceModel(
      studentId: json['studentid']?.toString() ?? '',
      instanceId:
      (json['linstanceid'] ?? json['sinstanceid'])?.toString() ?? '',
      scanTime: json['scannedat'] != null
          ? DateTime.parse(json['scannedat']).toLocal()
          : DateTime.now(),
      status: (json['ispresent'] == true) ? 'Present' : 'Absent',
      type: isLecture ? AttendanceType.lecture : AttendanceType.section,
      courseCode: json['coursecode']?.toString() ?? '',
      courseName: json['coursename']?.toString() ?? '',
    );
  }

  /// New factory — caller explicitly passes the type + optional course info.
  factory AttendanceModel.fromJsonWithType(
      Map<String, dynamic> json,
      AttendanceType type, {
        String courseCode = '',
        String courseName = '',
      }) {
    final instanceIdKey =
    type == AttendanceType.lecture ? 'linstanceid' : 'sinstanceid';
    return AttendanceModel(
      studentId: json['studentid']?.toString() ?? '',
      instanceId: json[instanceIdKey]?.toString() ?? '',
      scanTime: json['scannedat'] != null
          ? DateTime.parse(json['scannedat']).toLocal()
          : DateTime.now(),
      status: (json['ispresent'] == true) ? 'Present' : 'Absent',
      type: type,
      courseCode: courseCode,
      courseName: courseName,
    );
  }

  Map<String, dynamic> toJson() => {
    'studentid': studentId,
    'instanceid': instanceId,
    'scannedat': scanTime.toUtc().toIso8601String(),
    'ispresent': status == 'Present',
    'type': type == AttendanceType.lecture ? 'lecture' : 'section',
    'coursecode': courseCode,
    'coursename': courseName,
  };
}