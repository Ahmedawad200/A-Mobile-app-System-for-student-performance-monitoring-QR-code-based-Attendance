import 'package:flutter/foundation.dart';

class EvaluationSheet {
  String gradeId;
  double midterm;
  double final_;
  double practical;
  double year;
  double work;
  double totalGrade;
  String letterGrade;
  double qualityPoint;

  EvaluationSheet({
    required this.gradeId,
    required this.midterm,
    required this.final_,
    required this.practical,
    required this.year,
    required this.work,
    required this.totalGrade,
    required this.letterGrade,
    required this.qualityPoint,
  });

   void requiredDataRequest() {
    if (kDebugMode) debugPrint('Requesting required data for evaluation sheet: $gradeId');

    // 1. Fetch attendance data
    Map<String, dynamic> attendanceData = _fetchAttendanceData();

    // 2. Fetch quiz scores
    List<double> quizScores = _fetchQuizScores();

    // 3. Fetch assignment scores
    List<double> assignmentScores = _fetchAssignmentScores();

    // 4. Calculate total grade
    _calculateTotalGrade(attendanceData, quizScores, assignmentScores);

    // 5. Determine letter grade
    _determineLetterGrade();

    if (kDebugMode) debugPrint('Evaluation data calculated successfully');
  }

  Map<String, dynamic> _fetchAttendanceData() {
    if (kDebugMode) debugPrint('Fetching attendance data...');
    return {'lectures': 0.0, 'sections': 0.0};
  }

  List<double> _fetchQuizScores() {
    if (kDebugMode) debugPrint('Fetching quiz scores...');
    return [];
  }

  List<double> _fetchAssignmentScores() {
    if (kDebugMode) debugPrint('Fetching assignment scores...');
    return [];
  }

  void _calculateTotalGrade(Map<String, dynamic> attendance,
      List<double> quizzes,
      List<double> assignments) {
    if (kDebugMode) debugPrint('Calculating total grade...');
     totalGrade = midterm + final_ + practical + year + work;
  }

  void _determineLetterGrade() {
    if (kDebugMode) debugPrint('Determining letter grade...');
    if (totalGrade >= 97) {
      letterGrade = 'A+';
      qualityPoint = 4.0;
    } else if (totalGrade >= 93) {
      letterGrade = 'A';
      qualityPoint = 4.0;
    } else if (totalGrade >= 89) {
      letterGrade = 'A-';
      qualityPoint = 3.7;
    } else if (totalGrade >= 84) {
      letterGrade = 'B+';
      qualityPoint = 3.3;
    } else if (totalGrade >= 80) {
      letterGrade = 'B';
      qualityPoint = 3.0;
    } else if (totalGrade >= 76) {
      letterGrade = 'B-';
      qualityPoint = 2.7;
    } else if (totalGrade >= 73) {
      letterGrade = 'C+';
      qualityPoint = 2.3;
    } else if (totalGrade >= 70) {
      letterGrade = 'C';
      qualityPoint = 2.0;
    } else if (totalGrade >= 67) {
      letterGrade = 'C-';
      qualityPoint = 1.7;
    } else if (totalGrade >= 64) {
      letterGrade = 'D+';
      qualityPoint = 1.3;
    } else if (totalGrade >= 60) {
      letterGrade = 'D';
      qualityPoint = 1.0;
    } else {
      letterGrade = 'F';
      qualityPoint = 0.0;
    }
    if (kDebugMode) debugPrint('Letter grade: $letterGrade, Quality point: $qualityPoint');
  }

   void exportReport(String format) {
    if (kDebugMode) debugPrint('Exporting evaluation sheet $gradeId as $format');
  }
}
