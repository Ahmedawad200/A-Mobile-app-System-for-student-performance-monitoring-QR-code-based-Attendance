import 'package:flutter/foundation.dart';
import '../Student/data/models/Semester.dart';
import '../Student/domain/entities/Student.dart';
import 'SectionInstance.dart';

class SectionCourseOffering {
  String sectionOfferingId;
  Semester semester;

  SectionCourseOffering({
    required this.sectionOfferingId,
    required this.semester,
  });

   List<SectionInstance> getSectionInstances() {
    if (kDebugMode) debugPrint('Fetching section instances for offering: $sectionOfferingId');
    return [];
  }

   List<Student> getEnrolledStudents() {
    if (kDebugMode) debugPrint('Fetching enrolled students for section: $sectionOfferingId');
    return [];
  }
}
