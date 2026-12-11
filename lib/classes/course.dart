import 'package:flutter/foundation.dart';

class Course {
  String courseCode;
  String courseName;
  double creditHours;
  int prerequisites;
  String hasLab;

  Course({
    required this.courseCode,
    required this.courseName,
    required this.creditHours,
    required this.prerequisites,
    required this.hasLab,
  });

  /// Fetches matching course data based on search query
  void fetchMatchingData() {
    if (kDebugMode) debugPrint('Fetching matching data for course: $courseName ($courseCode)');

    // 1. Build search query
    String query = _buildSearchQuery();

    // 2. Execute database query
    List<Map<String, dynamic>> results = _executeQuery(query);

    // 3. Filter and sort results
    List<Map<String, dynamic>> filteredResults = _filterResults(results);

    // 4. Return matching courses
    if (kDebugMode) debugPrint('Found ${filteredResults.length} matching courses');
  }

  String _buildSearchQuery() {
    return 'SELECT * FROM courses WHERE courseCode = "$courseCode" OR courseName LIKE "%$courseName%"';
  }

  List<Map<String, dynamic>> _executeQuery(String query) {
    if (kDebugMode) debugPrint('Executing query: $query');
    return []; // Database results
  }

  List<Map<String, dynamic>> _filterResults(List<Map<String, dynamic>> results) {
    return results; // Apply additional filters
  }
}