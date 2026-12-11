import 'package:flutter/foundation.dart';

class SectionAssignment {
  String assignmentId;
  double score;

  SectionAssignment({
    required this.assignmentId,
    required this.score,
  });

  /// Submits assignment score
  void submitAssignment() {
    if (kDebugMode) debugPrint('Submitting assignment $assignmentId with score: $score');
  }

  /// Gets assignment details
  Map<String, dynamic> getAssignmentDetails() {
    if (kDebugMode) debugPrint('Getting details for assignment: $assignmentId');
    return {'assignmentId': assignmentId, 'score': score};
  }
}