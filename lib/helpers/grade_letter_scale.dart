/// University letter grade scale: single source of truth for percentage → letter.
/// Used by dashboard, course details, and prediction displays.
library;

/// Converts a total course percentage (0–100) to the institution letter grade.
String totalToLetter(double total) {
  if (total >= 97) return 'A+';
  if (total >= 93) return 'A';
  if (total >= 89) return 'A-';
  if (total >= 84) return 'B+';
  if (total >= 80) return 'B';
  if (total >= 76) return 'B-';
  if (total >= 73) return 'C+';
  if (total >= 70) return 'C';
  if (total >= 67) return 'C-';
  if (total >= 64) return 'D+';
  if (total >= 60) return 'D';
  return 'F';
}
