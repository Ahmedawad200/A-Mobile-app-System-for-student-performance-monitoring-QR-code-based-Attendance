// student_entity.dart

class StudentEntity {
  final String studentId;
  final String fullName;
  final String email;
  final String? major;
  final int? academicLevel;
  final double? currentGpa;
  final int totalCreditHoursEarned;
  final String? entryYear;

  StudentEntity({
    required this.studentId,
    required this.fullName,
    required this.email,
    this.major,
    this.academicLevel,
    this.currentGpa,
    this.totalCreditHoursEarned = 0,
    this.entryYear,
  });

  factory StudentEntity.fromModel(dynamic model) {
    return StudentEntity(
      studentId: model.studentId,
      fullName: model.fullName,
      email: model.email,
      major: model.major,
      academicLevel: model.academicLevel,
      currentGpa: model.currentGpa,
      totalCreditHoursEarned: model.totalCreditHoursEarned,
      entryYear: model.entryYear,
    );
  }

  // ── Serialisation (used by OfflineStudentsService for SQLite caching) ───────

  factory StudentEntity.fromJson(Map<String, dynamic> json) {
    return StudentEntity(
      studentId: json['studentId'] as String,
      fullName: json['fullName'] as String,
      email: json['email'] as String,
      major: json['major'] as String?,
      academicLevel: json['academicLevel'] as int?,
      currentGpa: (json['currentGpa'] as num?)?.toDouble(),
      totalCreditHoursEarned: (json['totalCreditHoursEarned'] as int?) ?? 0,
      entryYear: json['entryYear'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'fullName': fullName,
    'email': email,
    'major': major,
    'academicLevel': academicLevel,
    'currentGpa': currentGpa,
    'totalCreditHoursEarned': totalCreditHoursEarned,
    'entryYear': entryYear,
  };

  // ── Helpers ─────────────────────────────────────────────────────────────────

  /// Returns the academic level as a display string, e.g. "L1", "L2".
  String get academicLevelString {
    if (academicLevel == null) return 'Unknown';
    return 'L$academicLevel';
  }

  StudentEntity copyWith({
    String? studentId,
    String? fullName,
    String? email,
    String? major,
    int? academicLevel,
    double? currentGpa,
    int? totalCreditHoursEarned,
    String? entryYear,
  }) {
    return StudentEntity(
      studentId: studentId ?? this.studentId,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      major: major ?? this.major,
      academicLevel: academicLevel ?? this.academicLevel,
      currentGpa: currentGpa ?? this.currentGpa,
      totalCreditHoursEarned:
      totalCreditHoursEarned ?? this.totalCreditHoursEarned,
      entryYear: entryYear ?? this.entryYear,
    );
  }
}