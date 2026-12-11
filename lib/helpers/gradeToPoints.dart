import '../Student/data/models/Course.dart';
import '../Student/data/models/Semester.dart';

/// MTI university grade scale (حسابات جامعة MTI) – letter grades used in GPA.
const List<String> mtiGrades = [
  'A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'C-', 'D+', 'D', 'F',
];

/// MTI credit hours options (الساعات عندنا 3 او 6 بس).
const List<int> mtiCreditHours = [3, 6];

/// MTI official quality points per credit (Credit and Grading document).
/// Use exact values – no rounding – for accurate GPA (e.g. 3.57).
double gradeToPoints(String grade) {
  switch (grade) {
    case 'A+': return 4.0;
    case 'A':  return 3.8;
    case 'A-': return 3.6;
    case 'B+': return 3.4;
    case 'B':  return 3.2;
    case 'B-': return 3.0;
    case 'C+': return 2.8;
    case 'C':  return 2.6;
    case 'C-': return 2.4;
    case 'D+': return 2.2;
    case 'D':  return 2.0;
    case 'F':  return 0.0;
    default:   return 0.0;
  }
}

double calculateSemesterGpa(List<Course> courses) {
  double totalQ = 0;
  int totalCredits = 0;
  for (final c in courses) {
    final pts = gradeToPoints(c.grade);
    totalQ += pts * c.credits;
    totalCredits += c.credits;
  }
  return totalCredits == 0 ? 0.0 : totalQ / totalCredits;
}

double calculateCumulativeGpa(List<Semester> semesters) {
  double totalPoints = 0;
  int totalCredits = 0;
  for (final s in semesters) {
    totalPoints += s.gpa * s.totalCredits;
    totalCredits += s.totalCredits;
  }
  return totalCredits == 0 ? 0.0 : totalPoints / totalCredits;
}