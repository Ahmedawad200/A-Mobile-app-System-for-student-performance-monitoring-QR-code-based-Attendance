import 'package:flutter/foundation.dart';
import '../Student/data/models/Semester.dart';
import '../Student/domain/entities/Student.dart';
import 'LectureInstance.dart';

class LectureCourseOffering {
  String lectureOfferingId;
  int academicYear;
  Semester semester;
  String groupNumber;

  LectureCourseOffering({
    required this.lectureOfferingId,
    required this.academicYear,
    required this.semester,
    required this.groupNumber,
  });

  /// Gets all lecture instances for this offering
  List<LectureInstance> getLectureInstances() {
    if (kDebugMode) debugPrint('Fetching lecture instances for offering: $lectureOfferingId');
    // Query database for all lecture instances
    return [];
  }

  /// Gets enrolled students
  List<Student> getEnrolledStudents() {
    if (kDebugMode) debugPrint('Fetching enrolled students for offering: $lectureOfferingId');
    return [];
  }
}
